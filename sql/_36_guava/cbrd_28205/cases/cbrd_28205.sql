/**
 *  This test case verifies CBRD-28205: an ON term of a RIGHT OUTER JOIN that reads a table a preceding outer
 *  join fills with NULL is evaluated at that join, after the NULL padding.
 *
 *  Bug: the optimizer made such a term a join-time term only when the join that owns the ON clause was an
 *  INNER JOIN or a SEMI JOIN. Under a RIGHT OUTER JOIN the term stayed a scan filter of the padded table, ran
 *  before the padding and was not evaluated again at the join, so a RIGHT OUTER JOIN matched rows the term
 *  rejects.
 *  Fix: the check for a NULL-padded table is done for the ON terms of every join type. When a RIGHT OUTER
 *  JOIN ON has a term that cannot be TRUE when the padded table is NULL, the preceding joins that pad that
 *  table become INNER JOINs first, so the term stays a scan filter of the table. The join elimination by a
 *  foreign key is given up when a RIGHT OUTER JOIN follows and the elimination would move a term past it:
 *  the IS NOT NULL put on a nullable foreign key goes to WHERE, a leftover ON term goes to WHERE or to an
 *  outer join ON, or a join term that rejected the NULL-padded rows is dropped. Otherwise the primary key
 *  table is still eliminated. An IS NOT NULL in an ON or in an OR no longer replaces the one put in WHERE.
 *  With no RIGHT OUTER JOIN, the primary key table is kept when the join term is in a LEFT OUTER or ANTI
 *  JOIN ON, when the rest of its ON would move to a LEFT OUTER or ANTI JOIN ON or has no ON to move to, or
 *  when a primary key constant term has no child term with the same constant that filters rows or is in the
 *  same ON. Before, these gave wrong results, an error or a DELETE of rows the ON rejects.
 *  The primary key table is also kept when its primary key index is shared in a class hierarchy (an inherited
 *  primary key, or a subclass of the primary key table): the foreign key check accepts a key of any class in
 *  the hierarchy, but the primary key table scan reads its own rows only.
 *
 *  The expected result of each query is in its evaluate line. It is the result of the same query with the
 *  preceding join wrapped in a derived table that is not merged.
 *  The USE_MERGE hint is used with a RIGHT OUTER JOIN only in Case 19, where the join that pads the table
 *  becomes INNER: that merge join has a separate defect with a join-time term (CBRD-28206).
 *
 *  Coverage:
 *    Case 1-3:   issue form, RIGHT JOIN ON reads the padded table only: default, USE_NL, USE_HASH
 *    Case 4-5:   issue Q1 and Q2, RIGHT JOIN ON y.id is null / y.id > 3
 *    Case 6-12:  RIGHT JOIN ON predicates on the padded table: null rejecting, is null with ORDERED and
 *                each join method, nvl, with the right table, OR with the preserved table
 *    Case 13-15: controls: ANTI, LEFT and INNER JOIN with the same ON term
 *    Case 16:    RIGHT JOIN whose edge goes through the padded table only (the LEFT JOIN becomes INNER)
 *    Case 17:    two preceding LEFT JOINs, RIGHT JOIN ON the last padded table
 *    Case 18-19: the padded table comes from a preceding RIGHT JOIN, and with USE_MERGE and b.f = 1 (the
 *                RIGHT JOIN that pads b becomes INNER)
 *    Case 20:    the padded table has an index on the join column
 *    Case 21:    count over a RIGHT JOIN
 *    Case 22-23: indexed padded table, RIGHT JOIN ON b.f = 1 with the edge on b and on a
 *    Case 24-26: the LEFT or RIGHT JOINs before the RIGHT JOIN become INNER: padded by a preceding RIGHT
 *                JOIN, two RIGHT JOINs, c.v = b.v with b.id is null
 *    Case 27:    a function term that rejects NULL, abs (b.f) = 1 (the LEFT JOIN becomes INNER)
 *    Case 28-30: not rewritten: nothing pads b before c, field () and NOT BETWEEN that are TRUE on NULL
 *    Case 31-32: foreign key join elimination with a RIGHT JOIN after the primary key table
 *    Case 33:    DELETE with the RIGHT JOIN of Case 7
 *    Case 34-37: NOT NULL foreign key, the primary key table is eliminated before a RIGHT JOIN: in the
 *                middle, first with the join term only, extra ON term, join term in the RIGHT JOIN ON
 *    Case 38-47: the primary key table is kept: first with an extra child ON term, first before another
 *                table, heads the chain after a comma, the foreign key table or the primary key table
 *                padded before the join term, extra ON term before a LEFT JOIN, primary key constant term,
 *                nullable foreign key with the join term in the RIGHT JOIN ON or last after the padding,
 *                join term in a LEFT JOIN ON
 *    Case 48:    DELETE with the RIGHT JOIN of Case 38
 *    Case 49-50: nullable foreign key padded by a RIGHT JOIN with a.bid is not null in an earlier ON
 *    Case 51:    eliminated, the extra ON term reads a LEFT JOIN padded table and moves to the RIGHT JOIN ON
 *    Case 52-53: nullable foreign key eliminated, WHERE has a.bid is not null OR another term: without and
 *                with a RIGHT JOIN before the primary key table
 *    Case 54:    nullable foreign key eliminated, a.bid is not null in a LEFT JOIN ON
 *    Case 55-65: no RIGHT JOIN, the primary key table is kept: extra ON term before a LEFT JOIN or a NOT
 *                EXISTS, last after a LEFT JOIN, with ORDERED, join term in a LEFT JOIN ON, constant term
 *                b.id = 2 with an unrelated a.id = 1, b.id = 1 and a.bid = 1 in different LEFT JOIN ONs,
 *                WHERE b.id = 1 before a LEFT JOIN, last after a LEFT JOIN, with ORDERED, DELETE
 *    Case 66-69: no RIGHT JOIN, eliminated: extra ON term moves to an INNER JOIN ON, b.id = 1 in a LEFT JOIN
 *                ON with a.bid = 1 in WHERE, b.id = 1 alone in the primary key table ON, nullable foreign key
 *                before a LEFT JOIN
 *    Case 70-71: a child with a nullable foreign key and another foreign key, b.id = 1 in a LEFT JOIN ON with no
 *                child term or with a.bid = 1 in another LEFT JOIN ON, kept
 *    Case 72-73: a second primary key table after a comma, eliminated with the extra ON term of the first one in
 *                WHERE: before a LEFT JOIN, last
 *    Case 74:    the join term in an ANTI JOIN ON, kept
 *    Case 75:    b.id = 1 and a.bid = 1 in the same LEFT JOIN ON, eliminated
 *    Case 76-79: the primary key index is shared in a class hierarchy, kept: inherited primary key, with a
 *                LEFT JOIN after it, primary key table with a subclass, ALL with a subclass
 *    Case 80-82: eliminated: superclass without the primary key, foreign key inherited by the child,
 *                partitioned primary key table
 *    Case 83-91: a plan with the primary key table eliminated is cached, then the primary key table gets a
 *                subclass with a value only in it: prepared join after CREATE TABLE ... UNDER and after ALTER
 *                TABLE ... ADD SUPERCLASS, multi-table UPDATE and DELETE run again, a cached user query of the
 *                same shape as the rewritten join, scalar subquery, view, two primary key tables, and a control
 *                with DDL and DML that keep the result
 *    Case 92:    Case 83 with BIND_SENSITIVE, executed after the DDL with a value that makes it plan again
 *    Case 93:    Case 92 prepared while the transaction has an uncommitted trigger on the primary key table,
 *                rolled back before the subclass is created
 *    Case 94:    Case 93 with a savepoint rolled back between the trigger and the prepare
 *
 *  A plan with the primary key table eliminated did not read that table, so it was not dropped from the plan
 *  cache when the table changed, and a prepared statement or the same statement run again kept the elimination
 *  after the table got a subclass. Now the eliminated table stays in the class list of the plan, and the text
 *  that keys the plan cache marks it, so such a change compiles the statement again.
 */

drop table if exists t28205_m, t28205_n, t28205_o, t28205_x, t28205_y, t28205_z, t28205_a, t28205_b, t28205_c, t28205_d, t28205_bi;
drop table if exists t28205_hf, t28205_hc, t28205_hp, t28205_hq, t28205_hs, t28205_hd, t28205_hu, t28205_ht, t28205_he, t28205_hl, t28205_hn, t28205_pc, t28205_pp;
drop table if exists t28205_a2, t28205_km, t28205_ka, t28205_kan, t28205_kan2, t28205_kc2, t28205_kb, t28205_kb2, t28205_kc, t28205_kd;
drop view if exists t28205_v89;
drop table if exists t28205_c83, t28205_s83, t28205_p83, t28205_c84, t28205_o84, t28205_p84, t28205_c85, t28205_s85, t28205_p85;
drop table if exists t28205_c86, t28205_s86, t28205_p86, t28205_c87, t28205_s87, t28205_p87, t28205_c88, t28205_s88, t28205_p88;
drop table if exists t28205_c89, t28205_s89, t28205_p89, t28205_c90, t28205_s90, t28205_p90, t28205_q90, t28205_c91, t28205_p91;
drop table if exists t28205_c92, t28205_s92, t28205_p92, t28205_c93, t28205_s93, t28205_p93, t28205_c94, t28205_s94, t28205_p94;

create table t28205_m (a int);
create table t28205_n (a int, b int);
create table t28205_o (a int);
insert into t28205_m values (1);
insert into t28205_n values (5, 5);
insert into t28205_o values (1);

create table t28205_x (id int, k int, v int);
create table t28205_y (id int, k int);
create table t28205_z (id int, v int);
insert into t28205_x values (1, null, 1), (2, 5, 1), (3, null, 2);
insert into t28205_y values (10, 1);
insert into t28205_z values (100, 1), (200, 2), (300, 3);

create table t28205_a (id int, v int, w int);
create table t28205_b (id int, v int, f int);
create table t28205_c (id int, v int, g int);
create table t28205_d (id int, v int, h int);
insert into t28205_a values (1, 1, 10), (2, 2, 20), (3, 3, 30), (4, 4, 40), (5, null, 50);
insert into t28205_b values (10, 1, 1), (20, 2, 0), (21, 2, 1), (40, 4, null);
insert into t28205_c values (100, 1, 5), (200, 2, 5), (201, 2, 7), (300, 3, 5), (400, 4, 5), (600, 6, 5);
insert into t28205_d values (1000, 1, 1), (2000, 2, null);
create table t28205_bi (id int, v int, f int);
insert into t28205_bi select * from t28205_b;
create index i_t28205_bi_v on t28205_bi (v);
create index i_t28205_bi_f on t28205_bi (f, id);
update statistics on t28205_a, t28205_b, t28205_c, t28205_d, t28205_bi;

create table t28205_kb (id int primary key, f int);
create table t28205_ka (id int, bid int, foreign key (bid) references t28205_kb (id));
create table t28205_kc (id int, v int);
insert into t28205_kb values (1, 7), (2, 7), (3, 0);
insert into t28205_ka values (1, 1), (2, 2), (3, null), (4, 3);
insert into t28205_kc values (1, 1), (2, 2), (3, 5), (4, null), (5, 3);
create table t28205_kan (id int, bid int not null, foreign key (bid) references t28205_kb (id));
create table t28205_kd (id int, v int);
insert into t28205_kan values (1, 1), (2, 2), (4, 3);
insert into t28205_kd values (1, 1), (2, 2), (3, 9), (4, null);
create table t28205_kb2 (id int primary key);
create table t28205_km (id int, bid int, b2id int not null, foreign key (bid) references t28205_kb (id), foreign key (b2id) references t28205_kb2 (id));
insert into t28205_kb2 values (1), (2), (8);
insert into t28205_km values (1, 1, 1), (2, 2, 2), (3, null, 1), (4, 3, 2), (5, null, 2);
create table t28205_hs (id int primary key, v int);
create table t28205_hp under t28205_hs (w int);
create table t28205_hq under t28205_hs (z int);
create table t28205_hc (id int, pid int, foreign key (pid) references t28205_hp (id));
insert into t28205_hs values (1, 1);
insert into t28205_hp values (2, 2, 2);
insert into t28205_hq values (3, 3, 3);
insert into t28205_hc values (1, 1), (2, 2), (3, 3), (4, null);
create table t28205_ht (id int primary key, v int);
create table t28205_hu under t28205_ht (w int);
create table t28205_hd (id int, pid int, foreign key (pid) references t28205_ht (id));
insert into t28205_ht values (1, 1);
insert into t28205_hu values (2, 2, 2);
insert into t28205_hd values (1, 1), (2, 2), (4, null);
create table t28205_hn (v int);
create table t28205_hl under t28205_hn (id int primary key);
create table t28205_he (id int, pid int, foreign key (pid) references t28205_hl (id));
insert into t28205_hl values (1, 1);
insert into t28205_he values (1, 1), (4, null);
create table t28205_hf under t28205_ka (w int);
insert into t28205_hf values (7, 1, 0), (8, null, 0);
create table t28205_pp (id int primary key, v int) partition by hash (id) partitions 3;
create table t28205_pc (id int, pid int, foreign key (pid) references t28205_pp (id));
insert into t28205_pp values (1, 1), (2, 2), (3, 3);
insert into t28205_pc values (1, 1), (2, 2), (3, 3), (4, null);


evaluate 'Case 1: issue form, RIGHT JOIN ON n.b > 0; expected (NULL, NULL, 1)';
select m.a, n.a, o.a from t28205_m m left join t28205_n n on m.a = n.a right join t28205_o o on m.a = o.a and n.b > 0;

evaluate 'Case 2: Case 1 with USE_NL; expected (NULL, NULL, 1)';
select /*+ USE_NL */ m.a, n.a, o.a from t28205_m m left join t28205_n n on m.a = n.a right join t28205_o o on m.a = o.a and n.b > 0;

evaluate 'Case 3: Case 1 with USE_HASH; expected (NULL, NULL, 1)';
select /*+ USE_HASH */ m.a, n.a, o.a from t28205_m m left join t28205_n n on m.a = n.a right join t28205_o o on m.a = o.a and n.b > 0;

evaluate 'Case 4: issue Q1, RIGHT JOIN ON y.id is null; expected (NULL, NULL, 100) (3, NULL, 200) (NULL, NULL, 300)';
select x.id, y.id, z.id from (t28205_x x left outer join t28205_y y on x.v = y.k) right outer join t28205_z z on x.v = z.v and y.id is null order by 3, 1, 2;

evaluate 'Case 5: issue Q2, RIGHT JOIN ON y.id > 3; expected (1, 10, 100) (2, 10, 100) (NULL, NULL, 200) (NULL, NULL, 300)';
select x.id, y.id, z.id from (t28205_x x left outer join t28205_y y on x.v = y.k) right outer join t28205_z z on x.v = z.v and y.id > 3 order by 3, 1, 2;

evaluate 'Case 6: RIGHT JOIN ON b.f = 1; expected (1, 10, 100) (2, 21, 200) (2, 21, 201) (NULL, NULL, 300) (NULL, NULL, 400) (NULL, NULL, 600)';
select a.id, b.id, c.id from t28205_a a left join t28205_b b on b.v = a.v right join t28205_c c on c.v = a.v and b.f = 1 order by 3, 1, 2;

evaluate 'Case 7: RIGHT JOIN ON b.id is null, ORDERED; expected (NULL, NULL, 100) (NULL, NULL, 200) (NULL, NULL, 201) (3, NULL, 300) (NULL, NULL, 400) (NULL, NULL, 600)';
select /*+ ORDERED */ a.id, b.id, c.id from t28205_a a left join t28205_b b on b.v = a.v right join t28205_c c on c.v = a.v and b.id is null order by 3, 1, 2;

evaluate 'Case 8: Case 7 with USE_NL instead of ORDERED';
select /*+ USE_NL */ a.id, b.id, c.id from t28205_a a left join t28205_b b on b.v = a.v right join t28205_c c on c.v = a.v and b.id is null order by 3, 1, 2;

evaluate 'Case 9: Case 7 with USE_HASH instead of ORDERED';
select /*+ USE_HASH */ a.id, b.id, c.id from t28205_a a left join t28205_b b on b.v = a.v right join t28205_c c on c.v = a.v and b.id is null order by 3, 1, 2;

evaluate 'Case 10: RIGHT JOIN ON nvl (b.f, 0) = 0; expected (NULL, NULL, 100) (2, 20, 200) (2, 20, 201) (3, NULL, 300) (4, 40, 400) (NULL, NULL, 600)';
select a.id, b.id, c.id from t28205_a a left join t28205_b b on b.v = a.v right join t28205_c c on c.v = a.v and nvl (b.f, 0) = 0 order by 3, 1, 2;

evaluate 'Case 11: RIGHT JOIN ON nvl (b.f, 0) + c.g > 5; expected (1, 10, 100) (2, 21, 200) (2, 20, 201) (2, 21, 201) (NULL, NULL, 300) (NULL, NULL, 400) (NULL, NULL, 600)';
select a.id, b.id, c.id from t28205_a a left join t28205_b b on b.v = a.v right join t28205_c c on c.v = a.v and nvl (b.f, 0) + c.g > 5 order by 3, 1, 2;

evaluate 'Case 12: RIGHT JOIN ON (b.f = 1 or a.w > 25); expected (1, 10, 100) (2, 21, 200) (2, 21, 201) (3, NULL, 300) (4, 40, 400) (NULL, NULL, 600)';
select a.id, b.id, c.id from t28205_a a left join t28205_b b on b.v = a.v right join t28205_c c on c.v = a.v and (b.f = 1 or a.w > 25) order by 3, 1, 2;

evaluate 'Case 13: control, ANTI JOIN ON b.f = 1; expected (2, 20) (3, NULL) (4, 40) (5, NULL)';
select a.id, b.id from t28205_a a left join t28205_b b on b.v = a.v anti join t28205_c c on c.v = a.v and b.f = 1 order by 1, 2;

evaluate 'Case 14: control, LEFT JOIN ON b.id is null; expected (1, 10, NULL) (2, 20, NULL) (2, 21, NULL) (3, NULL, 300) (4, 40, NULL) (5, NULL, NULL)';
select a.id, b.id, c.id from t28205_a a left join t28205_b b on b.v = a.v left join t28205_c c on c.v = a.v and b.id is null order by 1, 2, 3;

evaluate 'Case 15: control, INNER JOIN ON b.id is null; expected (3, NULL, 300)';
select a.id, b.id, c.id from t28205_a a left join t28205_b b on b.v = a.v inner join t28205_c c on c.v = a.v and b.id is null order by 1, 2, 3;

evaluate 'Case 16: RIGHT JOIN ON c.v = b.v and b.f = 1, the LEFT JOIN becomes INNER; expected (1, 10, 100) (2, 21, 200) (2, 21, 201) (NULL, NULL, 300) (NULL, NULL, 400) (NULL, NULL, 600)';
--@queryplan
select a.id, b.id, c.id from t28205_a a left join t28205_b b on b.v = a.v right join t28205_c c on c.v = b.v and b.f = 1 order by 3, 1, 2;

evaluate 'Case 17: two LEFT JOINs, RIGHT JOIN ON d.h is null; expected (NULL, NULL, NULL, 100) (2, 20, 2000, 200) (2, 21, 2000, 200) (2, 20, 2000, 201) (2, 21, 2000, 201) (3, NULL, NULL, 300) (4, 40, NULL, 400) (NULL, NULL, NULL, 600)';
select a.id, b.id, d.id, c.id from t28205_a a left join t28205_b b on b.v = a.v left join t28205_d d on d.v = b.v right join t28205_c c on c.v = a.v and d.h is null order by 4, 1, 2, 3;

evaluate 'Case 18: padded by a preceding RIGHT JOIN, RIGHT JOIN ON b.id is null; expected as Case 7';
select a.id, b.id, c.id from t28205_b b right join t28205_a a on b.v = a.v right join t28205_c c on c.v = a.v and b.id is null order by 3, 1, 2;

evaluate 'Case 19: the joins of Case 18 with USE_MERGE, RIGHT JOIN ON b.f = 1, the RIGHT JOIN that pads b becomes INNER; expected (1, 10, 100) (2, 21, 200) (2, 21, 201) (NULL, NULL, 300) (NULL, NULL, 400) (NULL, NULL, 600)';
--@queryplan
select /*+ USE_MERGE */ a.id, b.id, c.id from t28205_b b right join t28205_a a on b.v = a.v right join t28205_c c on c.v = a.v and b.f = 1 order by 3, 1, 2;

evaluate 'Case 20: indexed padded table, RIGHT JOIN ON b.id is null; expected as Case 7';
select a.id, b.id, c.id from t28205_a a left join t28205_bi b on b.v = a.v right join t28205_c c on c.v = a.v and b.id is null order by 3, 1, 2;

evaluate 'Case 21: count over the RIGHT JOIN of Case 7; expected (6, 1, 0)';
select count(*), count(a.id), count(b.id) from t28205_a a left join t28205_b b on b.v = a.v right join t28205_c c on c.v = a.v and b.id is null;


evaluate 'Case 22: indexed padded table, RIGHT JOIN ON c.v = b.v and b.f = 1; expected (1, 10, 100) (2, 21, 200) (2, 21, 201) (NULL, NULL, 300) (NULL, NULL, 400) (NULL, NULL, 600)';
--@queryplan
select a.id, b.id, c.id from t28205_a a left join t28205_bi b on b.v = a.v right join t28205_c c on c.v = b.v and b.f = 1 order by 3, 1, 2;

evaluate 'Case 23: indexed padded table, RIGHT JOIN ON c.v = a.v and b.f = 1; expected (1, 10, 100) (2, 21, 200) (2, 21, 201) (NULL, NULL, 300) (NULL, NULL, 400) (NULL, NULL, 600)';
select a.id, b.id, c.id from t28205_a a left join t28205_bi b on b.v = a.v right join t28205_c c on c.v = a.v and b.f = 1 order by 3, 1, 2;

evaluate 'Case 24: a padded by a preceding RIGHT JOIN, RIGHT JOIN ON c.v = a.v; expected (1, 10, 100) (2, 20, 200) (2, 21, 200) (2, 20, 201) (2, 21, 201) (NULL, NULL, 300) (4, 40, 400) (NULL, NULL, 600)';
--@queryplan
select a.id, b.id, c.id from t28205_a a right join t28205_b b on b.v = a.v right join t28205_c c on c.v = a.v order by 3, 2, 1;

evaluate 'Case 25: two RIGHT JOINs, ON c.v = a.v then ON d.v = b.v; expected (1, 10, 100, 1000) (2, 20, 200, 2000) (2, 21, 200, 2000) (2, 20, 201, 2000) (2, 21, 201, 2000)';
--@queryplan
select a.id, b.id, c.id, d.id from t28205_a a left join t28205_b b on b.v = a.v right join t28205_c c on c.v = a.v right join t28205_d d on d.v = b.v order by 4, 3, 1, 2;

evaluate 'Case 26: RIGHT JOIN ON c.v = b.v and b.id is null; expected (NULL, NULL, 100) (NULL, NULL, 200) (NULL, NULL, 201) (NULL, NULL, 300) (NULL, NULL, 400) (NULL, NULL, 600)';
--@queryplan
select a.id, b.id, c.id from t28205_a a left join t28205_b b on b.v = a.v right join t28205_c c on c.v = b.v and b.id is null order by 3, 1, 2;

evaluate 'Case 27: RIGHT JOIN ON c.v = a.v and abs (b.f) = 1, a function term that rejects NULL, the LEFT JOIN becomes INNER; expected (1, 10, 100) (2, 21, 200) (2, 21, 201) (NULL, NULL, 300) (NULL, NULL, 400) (NULL, NULL, 600)';
--@queryplan
select a.id, b.id, c.id from t28205_a a left join t28205_b b on b.v = a.v right join t28205_c c on c.v = a.v and abs (b.f) = 1 order by 3, 1, 2;

evaluate 'Case 28: not rewritten, nothing pads b before c, RIGHT JOIN ON c.v = a.v; expected (1, 10, 100) (2, 20, 200) (2, 21, 200) (2, 20, 201) (2, 21, 201) (3, NULL, 300) (4, 40, 400) (NULL, NULL, 600)';
select a.id, b.id, c.id from t28205_b b right join t28205_a a on b.v = a.v right join t28205_c c on c.v = a.v order by 3, 1, 2;

evaluate 'Case 29: not rewritten, RIGHT JOIN ON c.v = a.v and field (b.f, 1) = 0 (TRUE on NULL); expected (NULL, NULL, 100) (2, 20, 200) (2, 20, 201) (3, NULL, 300) (4, 40, 400) (NULL, NULL, 600)';
select a.id, b.id, c.id from t28205_a a left join t28205_b b on b.v = a.v right join t28205_c c on c.v = a.v and field (b.f, 1) = 0 order by 3, 1, 2;

evaluate 'Case 30: not rewritten, RIGHT JOIN ON c.v = a.v and 1 not between b.f and 0 (TRUE on NULL); expected (1, 10, 100) (2, 20, 200) (2, 21, 200) (2, 20, 201) (2, 21, 201) (3, NULL, 300) (4, 40, 400) (NULL, NULL, 600)';
select a.id, b.id, c.id from t28205_a a left join t28205_b b on b.v = a.v right join t28205_c c on c.v = a.v and 1 not between b.f and 0 order by 3, 1, 2;

evaluate 'Case 31: foreign key, LEFT JOIN the primary key table, RIGHT JOIN ON c.v = a.id and b.id = a.bid; expected (1, 1) (2, 2) (NULL, 3) (NULL, 4) (NULL, 5)';
select a.id, c.id from t28205_ka a left join t28205_kb b on b.id = a.bid right join t28205_kc c on c.v = a.id and b.id = a.bid order by 2, 1;

evaluate 'Case 32: foreign key, INNER JOIN the primary key table, RIGHT JOIN ON c.v = a.id; expected (1, 1) (2, 2) (NULL, 3) (NULL, 4) (NULL, 5)';
select a.id, c.id from t28205_ka a inner join t28205_kb b on b.id = a.bid right join t28205_kc c on c.v = a.id order by 2, 1;

evaluate 'Case 33: DELETE with the RIGHT JOIN of Case 7, then the rows left; expected (1) (2) (4) (5)';
create table t28205_a2 as select * from t28205_a;
delete a from t28205_a2 a left join t28205_b b on b.v = a.v right join t28205_c c on c.v = a.v and b.id is null;
select id from t28205_a2 order by 1;

evaluate 'Case 34: NOT NULL foreign key, the primary key table in the middle is eliminated; expected (1, 1) (2, 2) (NULL, 3) (NULL, 4) (NULL, 5)';
--@queryplan
select a.id, c.id from t28205_kan a inner join t28205_kb b on b.id = a.bid right join t28205_kc c on c.v = a.id order by 2, 1;

evaluate 'Case 35: the primary key table first, the child ON has the join term only, eliminated; expected (1, 1) (2, 2) (NULL, 3) (NULL, 4) (NULL, 5)';
--@queryplan
select a.id, c.id from t28205_kb b inner join t28205_kan a on a.bid = b.id right join t28205_kc c on c.v = a.id order by 2, 1;

evaluate 'Case 36: a.id <> 2 in the primary key table ON moves to the RIGHT JOIN ON; expected (1, 1) (NULL, 2) (NULL, 3) (NULL, 4) (NULL, 5)';
--@queryplan
select a.id, c.id from t28205_kan a inner join t28205_kb b on b.id = a.bid and a.id <> 2 right join t28205_kc c on c.v = a.id order by 2, 1;

evaluate 'Case 37: the join term in the RIGHT JOIN ON; expected (1, 1) (NULL, 2) (NULL, 3) (NULL, 4) (NULL, 5)';
select a.id, c.id from t28205_kan a inner join t28205_kb b on a.id <> 2 right join t28205_kc c on c.v = a.id and b.id = a.bid order by 2, 1;

evaluate 'Case 38: the primary key table first, a.id <> 2 in the child ON, kept; expected (1, 1) (NULL, 2) (NULL, 3) (NULL, 4) (NULL, 5)';
--@queryplan
select a.id, c.id from t28205_kb b inner join t28205_kan a on a.bid = b.id and a.id <> 2 right join t28205_kc c on c.v = a.id order by 2, 1;

evaluate 'Case 39: the primary key table first, the next table is not the child; expected (1, 1, 1) (1, 2, 2) (NULL, NULL, 3) (NULL, NULL, 4) (NULL, NULL, 5)';
select d.id, a.id, c.id from t28205_kb b inner join t28205_kd d on d.id = 1 inner join t28205_kan a on a.bid = b.id right join t28205_kc c on c.v = a.id order by 3, 1, 2;

evaluate 'Case 40: the primary key table heads the join chain after a comma; expected (20)';
select count(*) from t28205_kd d, t28205_kb b inner join t28205_kan a on a.bid = b.id right join t28205_kc c on c.v = a.id;

evaluate 'Case 41: NOT NULL foreign key table padded by a RIGHT JOIN, then the primary key table; expected (1, 1) (2, 2)';
select a.id, c.id from t28205_kan a right join t28205_kc c on c.v = a.id inner join t28205_kb b on b.id = a.bid order by 2, 1;

evaluate 'Case 42: the primary key table padded by a RIGHT JOIN, then the foreign key table; expected (1, 1, 1) (1, 1, 2) (1, 1, 4) (2, 2, 1) (2, 2, 2) (2, 2, 4)';
select d.id, c.id, a.id from t28205_kd d inner join t28205_kb b on d.id > 0 right join t28205_kc c on c.v = d.v inner join t28205_kan a on a.bid = b.id order by 1, 2, 3;

evaluate 'Case 43: a.id <> 2 in the primary key table ON, LEFT JOIN, then RIGHT JOIN; expected (1, 1, 1) (NULL, NULL, 2) (NULL, NULL, 3) (NULL, NULL, 4) (NULL, NULL, 5)';
select a.id, d.id, c.id from t28205_kan a inner join t28205_kb b on b.id = a.bid and a.id <> 2 left join t28205_kd d on d.v = a.id right join t28205_kc c on c.v = a.id order by 3, 1, 2;

evaluate 'Case 44: b.id = 2 in the RIGHT JOIN ON; expected (NULL, 1) (NULL, 2) (NULL, 3) (NULL, 4) (NULL, 5)';
select a.id, c.id from t28205_kan a inner join t28205_kb b on b.id = a.bid and a.id = 1 right join t28205_kc c on c.v = a.id and b.id = 2 order by 2, 1;

evaluate 'Case 45: nullable foreign key, the join term in the RIGHT JOIN ON; expected (1, 1) (NULL, 2) (NULL, 3) (NULL, 4) (NULL, 5)';
select a.id, c.id from t28205_ka a inner join t28205_kb b on a.id <> 2 right join t28205_kc c on c.v = a.id and b.id = a.bid order by 2, 1;

evaluate 'Case 46: nullable foreign key padded by a RIGHT JOIN, the primary key table last with c.id < 3 in its ON; expected (1, 1) (2, 2)';
select a.id, c.id from t28205_ka a right join t28205_kc c on c.v = a.id inner join t28205_kb b on b.id = a.bid and c.id < 3 order by 2, 1;

evaluate 'Case 47: the join term in a LEFT JOIN ON, then RIGHT JOIN; expected (1, NULL, 1) (1, NULL, 1) (1, 1, 1) (NULL, NULL, 2) (NULL, NULL, 3) (NULL, NULL, 4) (NULL, NULL, 5)';
select a.id, d.id, c.id from t28205_kan a inner join t28205_kb b on a.id <> 2 left join t28205_kd d on d.v = a.id and a.bid = b.id right join t28205_kc c on c.v = a.id order by 3, 1, 2;

evaluate 'Case 48: DELETE with the RIGHT JOIN of Case 38, then the rows left; expected (0)';
create table t28205_kc2 as select * from t28205_kc;
delete c from t28205_kb b inner join t28205_kan a on a.bid = b.id and a.id <> 2 right join t28205_kc2 c on c.v = a.id;
select count(*) from t28205_kc2;

evaluate 'Case 49: nullable foreign key, RIGHT JOIN ON has a.bid is not null, then the primary key table; expected (1, 1) (2, 2)';
select a.id, c.id from t28205_ka a right join t28205_kc c on c.v = a.id and a.bid is not null inner join t28205_kb b on b.id = a.bid order by 2, 1;

evaluate 'Case 50: nullable foreign key, a.bid is not null in an INNER JOIN ON before the RIGHT JOIN; expected (1, 1, 1) (2, 2, 2)';
select a.id, d.id, c.id from t28205_ka a inner join t28205_kd d on d.v = a.id and a.bid is not null right join t28205_kc c on c.v = a.id inner join t28205_kb b on b.id = a.bid order by 3, 1, 2;

evaluate 'Case 51: e.id is null in the primary key table ON reads a LEFT JOIN padded table; expected (NULL, NULL, 1) (NULL, NULL, 2) (NULL, NULL, 3) (NULL, NULL, 4) (4, NULL, 5)';
--@queryplan
select a.id, e.id, c.id from t28205_kan a left join t28205_kd e on e.v = a.id inner join t28205_kb b on b.id = a.bid and e.id is null right join t28205_kc c on c.v = a.bid order by 3, 1, 2;

evaluate 'Case 52: nullable foreign key, WHERE (a.bid is not null or a.id = 3); expected (1) (2) (4)';
select a.id from t28205_ka a inner join t28205_kb b on b.id = a.bid where (a.bid is not null or a.id = 3) order by 1;

evaluate 'Case 53: nullable foreign key padded by a RIGHT JOIN, WHERE (a.bid is not null or c.id > 2); expected (1, 1) (2, 2)';
select a.id, c.id from t28205_ka a right join t28205_kc c on c.v = a.id inner join t28205_kb b on b.id = a.bid where (a.bid is not null or c.id > 2) order by 2, 1;

evaluate 'Case 54: nullable foreign key, a.bid is not null in a LEFT JOIN ON; expected (1, 1) (2, 2) (4, NULL)';
select a.id, d.id from t28205_ka a inner join t28205_kb b on b.id = a.bid left join t28205_kd d on d.v = a.id and a.bid is not null order by 1, 2;

evaluate 'Case 55: no RIGHT JOIN, a.id <> 2 in the primary key table ON, then LEFT JOIN, kept; expected (1, 1) (4, NULL)';
select a.id, d.id from t28205_kan a inner join t28205_kb b on b.id = a.bid and a.id <> 2 left join t28205_kd d on d.v = a.id order by 1, 2;

evaluate 'Case 56: a.id <> 2 in the primary key table ON, then NOT EXISTS, kept; expected (4)';
select a.id from t28205_kan a inner join t28205_kb b on b.id = a.bid and a.id <> 2 where not exists (select 1 from t28205_kd d where d.v = a.id) order by 1;

evaluate 'Case 57: the primary key table last after a LEFT JOIN, a.id <> 2 in its ON, kept; expected (1, 1) (4, NULL)';
select a.id, d.id from t28205_kan a left join t28205_kd d on d.v = a.id inner join t28205_kb b on b.id = a.bid and a.id <> 2 order by 1, 2;

evaluate 'Case 58: ORDERED, a.id <> 2 in the primary key table ON, kept; expected (1) (4)';
select /*+ ORDERED */ a.id from t28205_kan a inner join t28205_kb b on b.id = a.bid and a.id <> 2 order by 1;

evaluate 'Case 59: the join term in a LEFT JOIN ON, kept; expected (1, NULL) (1, NULL) (1, 1) (2, NULL) (2, NULL) (2, 2) (4, NULL) (4, NULL) (4, NULL)';
select a.id, d.id from t28205_kan a inner join t28205_kb b on a.id <> 9 left join t28205_kd d on d.v = a.id and b.id = a.bid order by 1, 2;

evaluate 'Case 60: b.id = 2 in a LEFT JOIN ON with an unrelated a.id = 1, kept; expected (1, NULL)';
select a.id, d.id from t28205_kan a inner join t28205_kb b on b.id = a.bid and a.id = 1 left join t28205_kd d on d.v = a.id and b.id = 2 order by 1, 2;

evaluate 'Case 61: b.id = 1 and a.bid = 1 in different LEFT JOIN ONs, kept; expected (1, 1, 1) (2, NULL, NULL) (4, NULL, NULL)';
select a.id, d.id, c.id from t28205_kan a inner join t28205_kb b on b.id = a.bid left join t28205_kd d on d.v = a.id and b.id = 1 left join t28205_kc c on c.v = a.id and a.bid = 1 order by 1, 2, 3;

evaluate 'Case 62: WHERE b.id = 1, LEFT JOIN after the primary key table, kept; expected (1, 1)';
select a.id, d.id from t28205_kan a inner join t28205_kb b on b.id = a.bid left join t28205_kd d on d.v = a.id where b.id = 1 order by 1, 2;

evaluate 'Case 63: WHERE b.id = 1, the primary key table last after a LEFT JOIN, kept; expected (1, 1)';
select a.id, d.id from t28205_kan a left join t28205_kd d on d.v = a.id inner join t28205_kb b on b.id = a.bid where b.id = 1 order by 1, 2;

evaluate 'Case 64: ORDERED, WHERE b.id = 1, kept; expected (1)';
select /*+ ORDERED */ a.id from t28205_kan a inner join t28205_kb b on b.id = a.bid where b.id = 1 order by 1;

evaluate 'Case 65: DELETE with a.id = 99 in the primary key table ON, then LEFT JOIN, deletes nothing; expected (3)';
create table t28205_kan2 (id int, bid int not null, foreign key (bid) references t28205_kb (id));
insert into t28205_kan2 select * from t28205_kan;
delete a from t28205_kan2 a inner join t28205_kb b on b.id = a.bid and a.id = 99 left join t28205_kd d on d.v = a.id;
select count(*) from t28205_kan2;

evaluate 'Case 66: a.id <> 2 in the primary key table ON moves to an INNER JOIN ON, eliminated; expected (1, 1, 1)';
--@queryplan
select a.id, c.id, d.id from t28205_kan a inner join t28205_kb b on b.id = a.bid and a.id <> 2 inner join t28205_kc c on c.v = a.id left join t28205_kd d on d.v = a.id order by 1, 2, 3;

evaluate 'Case 67: b.id = 1 in a LEFT JOIN ON, a.bid = 1 in WHERE, eliminated; expected (1, 1)';
--@queryplan
select a.id, d.id from t28205_kan a inner join t28205_kb b on b.id = a.bid left join t28205_kd d on d.v = a.id and b.id = 1 where a.bid = 1 order by 1, 2;

evaluate 'Case 68: b.id = 1 alone in the primary key table ON, the join term in WHERE, eliminated; expected (1, 1)';
--@queryplan
select a.id, d.id from t28205_kan a inner join t28205_kb b on b.id = 1 left join t28205_kd d on d.v = a.id where b.id = a.bid and a.bid = 1 order by 1, 2;

evaluate 'Case 69: nullable foreign key, LEFT JOIN after the primary key table, eliminated; expected (1, 1) (2, 2) (4, NULL)';
--@queryplan
select a.id, d.id from t28205_ka a inner join t28205_kb b on b.id = a.bid left join t28205_kd d on d.v = a.id order by 1, 2;

evaluate 'Case 70: nullable foreign key and another foreign key, b.id = 1 in a LEFT JOIN ON with no child term, kept; expected (1, 1) (2, NULL) (4, NULL)';
select a.id, d.id from t28205_km a inner join t28205_kb b on b.id = a.bid left join t28205_kd d on d.v = a.id and b.id = 1 order by 1, 2;

evaluate 'Case 71: nullable foreign key and another foreign key, b.id = 1 and a.bid = 1 in different LEFT JOIN ONs, kept; expected (1, 1, 1) (2, NULL, NULL) (4, NULL, NULL)';
select a.id, d.id, c.id from t28205_km a inner join t28205_kb b on b.id = a.bid left join t28205_kd d on d.v = a.id and b.id = 1 left join t28205_kc c on c.v = a.id and a.bid = 1 order by 1, 2, 3;

evaluate 'Case 72: a.id <> 2 in the primary key table ON before a comma, then a second primary key table before a LEFT JOIN, eliminated; expected (1, 1, 1) (4, NULL, 1)';
--@queryplan
select a.id, d.id, c.id from t28205_kan a left join t28205_kd d on d.v = a.id inner join t28205_kb b on b.id = a.bid and a.id <> 2, t28205_kb b2 left join t28205_kc c on c.id = 1 where b2.id = a.bid order by 1, 2, 3;

evaluate 'Case 73: a.id <> 2 in the primary key table ON before a comma, then a second primary key table last, eliminated; expected (1, 1) (4, NULL)';
--@queryplan
select a.id, d.id from t28205_km a left join t28205_kd d on d.v = a.id inner join t28205_kb2 p on p.id = a.b2id and a.id <> 2, t28205_kb b where b.id = a.bid order by 1, 2;

evaluate 'Case 74: the join term in an ANTI JOIN ON, kept; expected (1) (1) (2) (2) (4) (4) (4)';
select a.id from t28205_kan a inner join t28205_kb b on a.id <> 9 anti join t28205_kd d on d.v = a.id and b.id = a.bid order by 1;

evaluate 'Case 75: b.id = 1 and a.bid = 1 in the same LEFT JOIN ON, eliminated; expected (1, 1) (2, NULL) (4, NULL)';
--@queryplan
select a.id, d.id from t28205_kan a inner join t28205_kb b on b.id = a.bid left join t28205_kd d on d.v = a.id and b.id = 1 and a.bid = 1 order by 1, 2;

evaluate 'Case 76: the primary key is inherited, values only in the superclass and a sibling, kept; expected (2)';
select c.id from t28205_hc c, t28205_hp p where c.pid = p.id order by 1;

evaluate 'Case 77: Case 76 with a LEFT JOIN after the primary key table, kept; expected (2, 2)';
select c.id, d.id from t28205_hc c inner join t28205_hp p on p.id = c.pid left join t28205_kd d on d.v = c.id order by 1, 2;

evaluate 'Case 78: the primary key table has a subclass, a value only in the subclass, kept; expected (1)';
select c.id from t28205_hd c, t28205_ht p where c.pid = p.id order by 1;

evaluate 'Case 79: Case 78 with ALL, kept; expected (1) (2)';
select c.id from t28205_hd c, all t28205_ht p where c.pid = p.id order by 1;

evaluate 'Case 80: the superclass has no primary key and the primary key table has no subclass, eliminated; expected (1)';
--@queryplan
select c.id from t28205_he c, t28205_hl p where c.pid = p.id order by 1;

evaluate 'Case 81: the child inherits the foreign key, eliminated; expected (7)';
--@queryplan
select c.id from t28205_hf c, t28205_kb p where c.bid = p.id order by 1;

evaluate 'Case 82: partitioned primary key table, eliminated; expected (1) (2) (3)';
--@queryplan
select c.id from t28205_pc c, t28205_pp p where c.pid = p.id order by 1;

evaluate 'Case 83: prepared join with the primary key table eliminated, then CREATE TABLE ... UNDER the primary key table with a value only in the subclass; expected (1) before and after';
create table t28205_p83 (id int primary key);
create table t28205_c83 (id int, pid int, foreign key (pid) references t28205_p83 (id));
insert into t28205_p83 values (1);
insert into t28205_c83 values (1, 1), (4, null);
prepare s83 from 'select c.id from t28205_c83 c, t28205_p83 p where c.pid = p.id order by 1';
execute s83;
create table t28205_s83 under t28205_p83 (z int);
insert into t28205_s83 (id, z) values (7, 7);
insert into t28205_c83 values (7, 7);
execute s83;
deallocate prepare s83;

evaluate 'Case 84: Case 83 with ALTER TABLE ... ADD SUPERCLASS the primary key table; expected (1) before and after';
create table t28205_p84 (id int primary key);
create table t28205_c84 (id int, pid int, foreign key (pid) references t28205_p84 (id));
insert into t28205_p84 values (1);
insert into t28205_c84 values (1, 1), (4, null);
create table t28205_o84 (z int);
prepare s84 from 'select c.id from t28205_c84 c, t28205_p84 p where c.pid = p.id order by 1';
execute s84;
alter table t28205_o84 add superclass t28205_p84;
insert into t28205_o84 (id, z) values (7, 7);
insert into t28205_c84 values (7, 7);
execute s84;
deallocate prepare s84;

evaluate 'Case 85: multi-table UPDATE with the primary key table eliminated, run again after the primary key table gets a subclass; expected (1, 2) (4, 0) (7, 0)';
create table t28205_p85 (id int primary key);
create table t28205_c85 (id int, pid int, v int, foreign key (pid) references t28205_p85 (id));
insert into t28205_p85 values (1);
insert into t28205_c85 values (1, 1, 0), (4, null, 0);
update t28205_c85 c, t28205_p85 p set c.v = c.v + 1 where c.pid = p.id;
create table t28205_s85 under t28205_p85 (z int);
insert into t28205_s85 (id, z) values (7, 7);
insert into t28205_c85 values (7, 7, 0);
update t28205_c85 c, t28205_p85 p set c.v = c.v + 1 where c.pid = p.id;
select id, v from t28205_c85 order by 1;

evaluate 'Case 86: multi-table DELETE with the primary key table eliminated, run again after the primary key table gets a subclass; expected (1) (4) (7)';
create table t28205_p86 (id int primary key);
create table t28205_c86 (id int, pid int, v int, foreign key (pid) references t28205_p86 (id));
insert into t28205_p86 values (1);
insert into t28205_c86 values (1, 1, 0), (4, null, 0);
delete c from t28205_c86 c, t28205_p86 p where c.pid = p.id and c.v = 9;
create table t28205_s86 under t28205_p86 (z int);
insert into t28205_s86 (id, z) values (7, 7);
insert into t28205_c86 values (7, 7, 9);
delete c from t28205_c86 c, t28205_p86 p where c.pid = p.id and c.v = 9;
select id from t28205_c86 order by 1;

evaluate 'Case 87: a user query of the same shape as the rewritten join is cached first, then Case 83; expected (1) (1) before and (1) after';
create table t28205_p87 (id int primary key);
create table t28205_c87 (id int, pid int, foreign key (pid) references t28205_p87 (id));
insert into t28205_p87 values (1);
insert into t28205_c87 values (1, 1), (4, null);
select c.id from t28205_c87 c where c.pid is not null order by 1;
prepare s87 from 'select c.id from t28205_c87 c, t28205_p87 p where c.pid = p.id order by 1';
execute s87;
create table t28205_s87 under t28205_p87 (z int);
insert into t28205_s87 (id, z) values (7, 7);
insert into t28205_c87 values (7, 7);
execute s87;
deallocate prepare s87;

evaluate 'Case 88: Case 83 with the join in a scalar subquery; expected (1) before and after';
create table t28205_p88 (id int primary key);
create table t28205_c88 (id int, pid int, foreign key (pid) references t28205_p88 (id));
insert into t28205_p88 values (1);
insert into t28205_c88 values (1, 1), (4, null);
prepare s88 from 'select (select count(*) from t28205_c88 c, t28205_p88 p where c.pid = p.id) from db_root';
execute s88;
create table t28205_s88 under t28205_p88 (z int);
insert into t28205_s88 (id, z) values (7, 7);
insert into t28205_c88 values (7, 7);
execute s88;
deallocate prepare s88;

evaluate 'Case 89: Case 83 through a view over the join; expected (1) before and after';
create table t28205_p89 (id int primary key);
create table t28205_c89 (id int, pid int, foreign key (pid) references t28205_p89 (id));
insert into t28205_p89 values (1);
insert into t28205_c89 values (1, 1), (4, null);
create view t28205_v89 as select c.id from t28205_c89 c, t28205_p89 p where c.pid = p.id;
prepare s89 from 'select id from t28205_v89 order by 1';
execute s89;
create table t28205_s89 under t28205_p89 (z int);
insert into t28205_s89 (id, z) values (7, 7);
insert into t28205_c89 values (7, 7);
execute s89;
deallocate prepare s89;

evaluate 'Case 90: two primary key tables eliminated, the second one gets a subclass; expected (1) before and after';
create table t28205_p90 (id int primary key);
create table t28205_q90 (id int primary key);
create table t28205_c90 (id int, pid int, qid int, foreign key (pid) references t28205_p90 (id), foreign key (qid) references t28205_q90 (id));
insert into t28205_p90 values (1);
insert into t28205_q90 values (1);
insert into t28205_c90 values (1, 1, 1), (4, null, null);
prepare s90 from 'select c.id from t28205_c90 c, t28205_p90 p, t28205_q90 q where c.pid = p.id and c.qid = q.id order by 1';
execute s90;
create table t28205_s90 under t28205_q90 (z int);
insert into t28205_s90 (id, z) values (7, 7);
insert into t28205_c90 values (7, 1, 7);
execute s90;
deallocate prepare s90;

evaluate 'Case 91: control, UPDATE STATISTICS, a new column and a new value in the primary key table; expected (1) before and (1) (2) after';
create table t28205_p91 (id int primary key);
create table t28205_c91 (id int, pid int, foreign key (pid) references t28205_p91 (id));
insert into t28205_p91 values (1);
insert into t28205_c91 values (1, 1), (4, null);
prepare s91 from 'select c.id from t28205_c91 c, t28205_p91 p where c.pid = p.id order by 1';
execute s91;
update statistics on t28205_p91;
alter table t28205_p91 add column w int;
insert into t28205_p91 (id) values (2);
insert into t28205_c91 values (2, 2);
execute s91;
deallocate prepare s91;

evaluate 'Case 92: Case 83 with BIND_SENSITIVE, executed after the DDL with a value in another histogram bucket; expected (1) before and after';
create table t28205_p92 (id int primary key);
create table t28205_c92 (id int, pid int, foreign key (pid) references t28205_p92 (id));
insert into t28205_p92 values (1);
insert into t28205_c92 values (1, 1), (4, null);
insert into t28205_c92 select rownum + 100, null from db_class a, db_class b limit 2000;
create index t28205_i92 on t28205_c92 (id);
update statistics on t28205_c92 with fullscan;
update statistics on t28205_p92 with fullscan;
prepare s92 from 'select /*+ BIND_SENSITIVE */ c.id from t28205_c92 c, t28205_p92 p where c.pid = p.id and c.id < ? order by 1';
execute s92 using 50;
execute s92 using 60;
create table t28205_s92 under t28205_p92 (z int);
insert into t28205_s92 (id, z) values (7, 7);
insert into t28205_c92 values (7, 7);
execute s92 using 3000;
deallocate prepare s92;

evaluate 'Case 93: Case 92 prepared under an uncommitted trigger on the primary key table, rolled back before the subclass is created and committed; expected (1) before and after';
autocommit off;
create table t28205_p93 (id int primary key);
create table t28205_c93 (id int, pid int, foreign key (pid) references t28205_p93 (id));
insert into t28205_p93 values (1);
insert into t28205_c93 values (1, 1), (4, null);
insert into t28205_c93 select rownum + 100, null from db_class a, db_class b limit 2000;
create index t28205_i93 on t28205_c93 (id);
update statistics on t28205_c93 with fullscan;
update statistics on t28205_p93 with fullscan;
commit;
create trigger t28205_g93 before insert on t28205_p93 execute print 'x';
prepare s93 from 'select /*+ BIND_SENSITIVE */ c.id from t28205_c93 c, t28205_p93 p where c.pid = p.id and c.id < ? order by 1';
execute s93 using 50;
execute s93 using 60;
rollback;
create table t28205_s93 under t28205_p93 (z int);
insert into t28205_s93 (id, z) values (7, 7);
insert into t28205_c93 values (7, 7);
commit;
execute s93 using 3000;
deallocate prepare s93;
commit;
autocommit on;

evaluate 'Case 94: Case 93 with a savepoint rolled back between the trigger and the prepare; expected (1) before and after';
autocommit off;
create table t28205_p94 (id int primary key);
create table t28205_c94 (id int, pid int, foreign key (pid) references t28205_p94 (id));
insert into t28205_p94 values (1);
insert into t28205_c94 values (1, 1), (4, null);
insert into t28205_c94 select rownum + 100, null from db_class a, db_class b limit 2000;
create index t28205_i94 on t28205_c94 (id);
update statistics on t28205_c94 with fullscan;
update statistics on t28205_p94 with fullscan;
commit;
create trigger t28205_g94 before insert on t28205_p94 execute print 'x';
savepoint sp94;
rollback to savepoint sp94;
prepare s94 from 'select /*+ BIND_SENSITIVE */ c.id from t28205_c94 c, t28205_p94 p where c.pid = p.id and c.id < ? order by 1';
execute s94 using 50;
execute s94 using 60;
rollback;
create table t28205_s94 under t28205_p94 (z int);
insert into t28205_s94 (id, z) values (7, 7);
insert into t28205_c94 values (7, 7);
commit;
execute s94 using 3000;
deallocate prepare s94;
commit;
autocommit on;

drop table if exists t28205_m, t28205_n, t28205_o, t28205_x, t28205_y, t28205_z, t28205_a, t28205_b, t28205_c, t28205_d, t28205_bi;
drop table if exists t28205_hf, t28205_hc, t28205_hp, t28205_hq, t28205_hs, t28205_hd, t28205_hu, t28205_ht, t28205_he, t28205_hl, t28205_hn, t28205_pc, t28205_pp;
drop table if exists t28205_a2, t28205_km, t28205_ka, t28205_kan, t28205_kan2, t28205_kc2, t28205_kb, t28205_kb2, t28205_kc, t28205_kd;
drop view if exists t28205_v89;
drop table if exists t28205_c83, t28205_s83, t28205_p83, t28205_c84, t28205_o84, t28205_p84, t28205_c85, t28205_s85, t28205_p85;
drop table if exists t28205_c86, t28205_s86, t28205_p86, t28205_c87, t28205_s87, t28205_p87, t28205_c88, t28205_s88, t28205_p88;
drop table if exists t28205_c89, t28205_s89, t28205_p89, t28205_c90, t28205_s90, t28205_p90, t28205_q90, t28205_c91, t28205_p91;
drop table if exists t28205_c92, t28205_s92, t28205_p92, t28205_c93, t28205_s93, t28205_p93, t28205_c94, t28205_s94, t28205_p94;
