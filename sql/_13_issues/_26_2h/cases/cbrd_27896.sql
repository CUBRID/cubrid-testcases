/**
 *  This test case verifies CBRD-27896: A derived table column made from NEXT_VALUE gives a different serial value at each reference
 *
 *  Before the fix, the query rewrite merged a derived table whose select list has a serial NEXT_VALUE into the
 *  main query, or pushed a main query term into it, and so copied serial_next_value to each place that reads the
 *  column: one row got as many serial values as the main query had references to the column. A main query term
 *  with NEXT_VALUE was also pushed into a derived table of an inner join, where it was evaluated for each row that
 *  the derived table reads in place of each row of the main query. After the fix, NEXT_VALUE stops merging and
 *  pushing as RANDOM does: a derived table with NEXT_VALUE is not merged, a term that reads its NEXT_VALUE column
 *  is not pushed, and a term that holds an expression which can return a different value on each evaluation is
 *  not pushed for any join. A NEXT_VALUE column of a derived table gives one value to a row, however many times
 *  the main query reads it.
 *
 *  Each query is followed by its twin with NO_MERGE and NO_PUSH_PRED hints, which take neither path, after the
 *  serial is created again: the two must print the same rows and leave the serial at the same value. The
 *  queries print values that do not depend on the order in which the rows meet NEXT_VALUE.
 *
 *  Coverage:
 *    Case 1:  a generated key put into two columns of a row keeps one value
 *    Case 2:  a filter on a generated key sees the value that the row returns
 *    Case 3:  a NOT EXISTS check on a generated key checks the value that is inserted
 *    Case 4:  a term with NEXT_VALUE on an outer joined derived table is evaluated once per row
 *    Case 5:  a derived table on the preserved side of a LEFT JOIN gives one value per row of it
 *    Case 6:  a derived table with NEXT_VALUE in its WHERE clause is evaluated once per row of it
 *    Case 7:  a filter on a generated key of a derived table kept by NO_MERGE sees the value that the row returns
 *    Case 8:  a generated key put into a select list column and an expression keeps one value
 *    Case 9:  a term with NEXT_VALUE on a DISTINCT derived table is evaluated once per row of it
 *    Case 10: a view with NEXT_VALUE gives one value per row of it
 *    Case 11: a filter on a generated key of a UNION ALL derived table sees the value that the row returns
 *    Case 12: a CTE with NEXT_VALUE read twice in a row gives one value per row of it
 *    Case 13: an UPDATE joined with a derived table puts one generated key into two columns of a row
 *    Case 14: an aggregate over a derived table with NEXT_VALUE in a scalar subquery reads one value per row of it
 *    Case 15: a DELETE joined with a derived table matches one generated key with two columns of a row
 *    Case 16: a filter on a UNION ALL derived table with NEXT_VALUE only in its second operand sees the value that the row returns
 *    Case 17: a GROUP BY on a generated key groups and aggregates one value per row
 *    Case 18: a correlated scalar subquery that reads a generated key reads the value that the row returns
 *    Case 19: a derived table with NEXT_VALUE inner joined with another table on another column gives one value per row
 *    Case 20: a term with NEXT_VALUE on an inner joined derived table is evaluated once per row of the join
 */

drop view if exists v_gen;
drop table if exists t_src, t_orders, t_keys, t_left, t_right, t_n1, t_n2, t_staging, t_dup, t_upd;
drop serial if exists s_gen;
drop table if exists t_del, t_match;

create table t_src (c int);
insert into t_src values (1), (2), (3);
create table t_orders (id int primary key, code varchar (20));
create table t_keys (id int primary key);
create table t_left (c1 int);
insert into t_left values (1), (2), (3);
-- the same c15 on every row, so that the result of Case 4 does not depend on the order in which the rows meet NEXT_VALUE
create table t_right (c3 int, c15 int, c4 varchar (10));
insert into t_right values (1, 3, 'x'), (2, 3, 'x'), (3, 3, 'x');
create table t_n1 (id int primary key, a int);
insert into t_n1 values (1, 1), (2, 1), (3, 1);
create table t_n2 (id int primary key, a int);
insert into t_n2 values (1, 1);
create table t_staging (name varchar (20));
insert into t_staging values ('kim'), ('lee'), ('park');
-- two rows for each value of c, so that a DISTINCT derived table has fewer rows than its table, and no value of c
-- below the number of its distinct values, so that the result of Case 9 does not depend on the order in which they meet NEXT_VALUE
create table t_dup (c int);
insert into t_dup values (4), (4), (5), (5), (3), (3);
create table t_upd (id int primary key, v1 int, v2 int);
insert into t_upd (id) values (1), (2), (3);
-- the row (1, 2) has a different value in its two columns, so that a DELETE which matches one generated key with both columns keeps it
create table t_del (id int, id2 int);
insert into t_del values (1, 1), (2, 2), (3, 3), (1, 2);
-- one row for each distinct value of t_dup, so that a term of Case 20 that is not pushed runs once per row of the join in either join order
create table t_match (c int);
insert into t_match values (3), (4), (5);

evaluate 'Case 1: a generated key put into two columns of a row keeps one value; result = (1, ORD-1) (2, ORD-2) (3, ORD-3)';
create serial s_gen start with 1 nocache;
insert into t_orders (id, code) select v, 'ORD-' || v from (select s_gen.next_value v from t_src) x;
select id, code from t_orders order by id;
select s_gen.current_value from db_root;
delete from t_orders;
drop serial s_gen;
create serial s_gen start with 1 nocache;
insert into t_orders (id, code) select /*+ NO_PUSH_PRED */ v, 'ORD-' || v from (select /*+ NO_MERGE */ s_gen.next_value v from t_src) x;
select id, code from t_orders order by id;
select s_gen.current_value from db_root;
delete from t_orders;
drop serial s_gen;

evaluate 'Case 2: a filter on a generated key sees the value that the row returns; result = 2';
create serial s_gen start with 1 nocache;
select v from (select s_gen.next_value v from t_src) x where mod (v, 2) = 0 order by v;
select s_gen.current_value from db_root;
drop serial s_gen;
create serial s_gen start with 1 nocache;
select /*+ NO_PUSH_PRED */ v from (select /*+ NO_MERGE */ s_gen.next_value v from t_src) x where mod (v, 2) = 0 order by v;
select s_gen.current_value from db_root;
drop serial s_gen;

evaluate 'Case 3: a NOT EXISTS check on a generated key checks the value that is inserted; result = 1, 2, 3, 4, 6';
insert into t_keys values (2), (4), (6);
create serial s_gen start with 1 nocache;
insert into t_keys (id) select v from (select s_gen.next_value v from t_src) x where not exists (select 1 from t_keys k where k.id = x.v);
select id from t_keys order by id;
select s_gen.current_value from db_root;
delete from t_keys;
insert into t_keys values (2), (4), (6);
drop serial s_gen;
create serial s_gen start with 1 nocache;
insert into t_keys (id) select /*+ NO_PUSH_PRED */ v from (select /*+ NO_MERGE */ s_gen.next_value v from t_src) x where not exists (select 1 from t_keys k where k.id = x.v);
select id from t_keys order by id;
select s_gen.current_value from db_root;
delete from t_keys;
drop serial s_gen;

-- the NO_MERGE hint keeps the derived table, so that the term on its outer joined side could be pushed into it
evaluate 'Case 4: a term with NEXT_VALUE on an outer joined derived table is evaluated once per row; result = 3 rows';
create serial s_gen start with 1 nocache;
select a.c1, b.c15 from t_left a left join (select /*+ NO_MERGE */ c3, c15, c4 from t_right) b on a.c1 = b.c3 where b.c15 >= s_gen.next_value or b.c4 = 'q' order by 1;
select s_gen.current_value from db_root;
drop serial s_gen;
create serial s_gen start with 1 nocache;
select /*+ NO_PUSH_PRED */ a.c1, b.c15 from t_left a left join (select /*+ NO_MERGE */ c3, c15, c4 from t_right) b on a.c1 = b.c3 where b.c15 >= s_gen.next_value or b.c4 = 'q' order by 1;
select s_gen.current_value from db_root;
drop serial s_gen;

evaluate 'Case 5: a derived table on the preserved side of a LEFT JOIN gives one value per row of it; result = 1 on all three rows';
create serial s_gen start with 1 nocache;
select v.nv, t_n1.id from (select a, s_gen.next_value nv from t_n2) v left join t_n1 on t_n1.a = v.a order by 2;
select s_gen.current_value from db_root;
drop serial s_gen;
create serial s_gen start with 1 nocache;
select /*+ NO_PUSH_PRED */ v.nv, t_n1.id from (select /*+ NO_MERGE */ a, s_gen.next_value nv from t_n2) v left join t_n1 on t_n1.a = v.a order by 2;
select s_gen.current_value from db_root;
drop serial s_gen;

evaluate 'Case 6: a derived table with NEXT_VALUE in its WHERE clause is evaluated once per row of it; result = serial 1';
create serial s_gen start with 1 nocache;
select count (*) from t_n1 left join (select a from t_n2 where s_gen.next_value > 0) v on t_n1.a = v.a;
select s_gen.current_value from db_root;
drop serial s_gen;
create serial s_gen start with 1 nocache;
select /*+ NO_PUSH_PRED */ count (*) from t_n1 left join (select /*+ NO_MERGE */ a from t_n2 where s_gen.next_value > 0) v on t_n1.a = v.a;
select s_gen.current_value from db_root;
drop serial s_gen;

-- the NO_MERGE hint keeps the derived table, so that the term on its generated key could be pushed into it
evaluate 'Case 7: a filter on a generated key of a derived table kept by NO_MERGE sees the value that the row returns; result = 2, 3';
create serial s_gen start with 1 nocache;
select v.new_id from (select /*+ NO_MERGE */ s_gen.next_value new_id, name from t_staging) v where v.new_id > 1 order by 1;
select s_gen.current_value from db_root;
drop serial s_gen;
create serial s_gen start with 1 nocache;
select /*+ NO_PUSH_PRED */ v.new_id from (select /*+ NO_MERGE */ s_gen.next_value new_id, name from t_staging) v where v.new_id > 1 order by 1;
select s_gen.current_value from db_root;
drop serial s_gen;

evaluate 'Case 8: a generated key put into a select list column and an expression keeps one value; result = (1, C-1) (2, C-2) (3, C-3)';
create serial s_gen start with 1 nocache;
select v.new_id, 'C-' || v.new_id code from (select s_gen.next_value new_id, name from t_staging) v order by 1;
select s_gen.current_value from db_root;
drop serial s_gen;
create serial s_gen start with 1 nocache;
select /*+ NO_PUSH_PRED */ v.new_id, 'C-' || v.new_id code from (select /*+ NO_MERGE */ s_gen.next_value new_id, name from t_staging) v order by 1;
select s_gen.current_value from db_root;
drop serial s_gen;

-- a term pushed into a DISTINCT derived table goes to its WHERE clause, which reads the six rows of t_dup, not the three distinct rows
evaluate 'Case 9: a term with NEXT_VALUE on a DISTINCT derived table is evaluated once per row of it; result = 3, 4, 5 and serial 3';
create serial s_gen start with 1 nocache;
select x.c from (select /*+ NO_MERGE */ distinct c from t_dup) x where x.c >= s_gen.next_value order by 1;
select s_gen.current_value from db_root;
drop serial s_gen;
create serial s_gen start with 1 nocache;
select /*+ NO_PUSH_PRED */ x.c from (select /*+ NO_MERGE */ distinct c from t_dup) x where x.c >= s_gen.next_value order by 1;
select s_gen.current_value from db_root;
drop serial s_gen;

evaluate 'Case 10: a view with NEXT_VALUE gives one value per row of it; result = (1, 1) (2, 2) (3, 3)';
create serial s_gen start with 1 nocache;
create view v_gen as select c, s_gen.next_value nv from t_src;
select v_gen.nv, v_gen.nv - v_gen.c + v_gen.c nv_again from v_gen order by 1;
select s_gen.current_value from db_root;
drop view v_gen;
drop serial s_gen;
create serial s_gen start with 1 nocache;
create view v_gen as select /*+ NO_MERGE */ c, s_gen.next_value nv from t_src;
select /*+ NO_PUSH_PRED */ v_gen.nv, v_gen.nv - v_gen.c + v_gen.c nv_again from v_gen order by 1;
select s_gen.current_value from db_root;
drop view v_gen;
drop serial s_gen;

evaluate 'Case 11: a filter on a generated key of a UNION ALL derived table sees the value that the row returns; result = (3, 3) (4, 4) (5, 5) (6, 6) and serial 6';
create serial s_gen start with 1 nocache;
select x.v, x.v + 0 v_again from (select s_gen.next_value v from t_src union all select s_gen.next_value v from t_src) x where x.v > 2 order by 1;
select s_gen.current_value from db_root;
drop serial s_gen;
create serial s_gen start with 1 nocache;
select /*+ NO_PUSH_PRED */ x.v, x.v + 0 v_again from (select /*+ NO_MERGE */ s_gen.next_value v from t_src union all select /*+ NO_MERGE */ s_gen.next_value v from t_src) x where x.v > 2 order by 1;
select s_gen.current_value from db_root;
drop serial s_gen;

evaluate 'Case 12: a CTE with NEXT_VALUE read twice in a row gives one value per row of it; result = (1, 1) (2, 2) (3, 3)';
create serial s_gen start with 1 nocache;
with c as (select s_gen.next_value v, c from t_src) select v, v + 0 v_again from c order by 1;
select s_gen.current_value from db_root;
drop serial s_gen;
create serial s_gen start with 1 nocache;
with c as (select /*+ NO_MERGE */ s_gen.next_value v, c from t_src) select /*+ NO_PUSH_PRED */ v, v + 0 v_again from c order by 1;
select s_gen.current_value from db_root;
drop serial s_gen;

-- the UPDATE has no term on the derived table alone to push, so its twin takes only the NO_MERGE hint
evaluate 'Case 13: an UPDATE joined with a derived table puts one generated key into two columns of a row; result = 3 rows, sum (v1) = sum (v2) = 6';
create serial s_gen start with 1 nocache;
update t_upd, (select id, s_gen.next_value v from t_n1) x set t_upd.v1 = x.v, t_upd.v2 = x.v where t_upd.id = x.id;
select count (*), sum (v1), sum (v2) from t_upd;
select s_gen.current_value from db_root;
update t_upd set v1 = null, v2 = null;
drop serial s_gen;
create serial s_gen start with 1 nocache;
update t_upd, (select /*+ NO_MERGE */ id, s_gen.next_value v from t_n1) x set t_upd.v1 = x.v, t_upd.v2 = x.v where t_upd.id = x.id;
select count (*), sum (v1), sum (v2) from t_upd;
select s_gen.current_value from db_root;
drop serial s_gen;

evaluate 'Case 14: an aggregate over a derived table with NEXT_VALUE in a scalar subquery reads one value per row of it; result = 4 and serial 3';
create serial s_gen start with 1 nocache;
select (select max (v) + min (v) from (select s_gen.next_value v from t_src) x) max_plus_min from db_root;
select s_gen.current_value from db_root;
drop serial s_gen;
create serial s_gen start with 1 nocache;
select (select /*+ NO_PUSH_PRED */ max (v) + min (v) from (select /*+ NO_MERGE */ s_gen.next_value v from t_src) x) max_plus_min from db_root;
select s_gen.current_value from db_root;
drop serial s_gen;

-- the DELETE has no term on the derived table alone to push, so its twin takes only the NO_MERGE hint
evaluate 'Case 15: a DELETE joined with a derived table matches one generated key with two columns of a row; result = (1, 2) left and serial 3';
create serial s_gen start with 1 nocache;
delete t_del from t_del, (select s_gen.next_value v from t_src) x where t_del.id = x.v and t_del.id2 = x.v + 0;
select id, id2 from t_del order by 1, 2;
select s_gen.current_value from db_root;
delete from t_del;
insert into t_del values (1, 1), (2, 2), (3, 3), (1, 2);
drop serial s_gen;
create serial s_gen start with 1 nocache;
delete t_del from t_del, (select /*+ NO_MERGE */ s_gen.next_value v from t_src) x where t_del.id = x.v and t_del.id2 = x.v + 0;
select id, id2 from t_del order by 1, 2;
select s_gen.current_value from db_root;
drop serial s_gen;

evaluate 'Case 16: a filter on a UNION ALL derived table with NEXT_VALUE only in its second operand sees the value that the row returns; result = (2, 2) (3, 3) (11, 11) (12, 12) (13, 13) and serial 3';
create serial s_gen start with 1 nocache;
select x.v, x.v + 0 v_again from (select c + 10 v from t_src union all select s_gen.next_value v from t_src) x where x.v > 1 order by 1;
select s_gen.current_value from db_root;
drop serial s_gen;
create serial s_gen start with 1 nocache;
select /*+ NO_PUSH_PRED */ x.v, x.v + 0 v_again from (select /*+ NO_MERGE */ c + 10 v from t_src union all select /*+ NO_MERGE */ s_gen.next_value v from t_src) x where x.v > 1 order by 1;
select s_gen.current_value from db_root;
drop serial s_gen;

evaluate 'Case 17: a GROUP BY on a generated key groups and aggregates one value per row; result = (1, 1, 1) (2, 1, 2) (3, 1, 3)';
create serial s_gen start with 1 nocache;
select x.v, count (*) cnt, max (x.v + 0) v_again from (select s_gen.next_value v, c from t_src) x group by x.v order by 1;
select s_gen.current_value from db_root;
drop serial s_gen;
create serial s_gen start with 1 nocache;
select /*+ NO_PUSH_PRED */ x.v, count (*) cnt, max (x.v + 0) v_again from (select /*+ NO_MERGE */ s_gen.next_value v, c from t_src) x group by x.v order by 1;
select s_gen.current_value from db_root;
drop serial s_gen;

evaluate 'Case 18: a correlated scalar subquery that reads a generated key reads the value that the row returns; result = (1, 10) (2, 20) (3, 30)';
create serial s_gen start with 1 nocache;
select x.v, (select x.v * 10 from db_root) v_times_10 from (select s_gen.next_value v, c from t_src) x order by 1;
select s_gen.current_value from db_root;
drop serial s_gen;
create serial s_gen start with 1 nocache;
select /*+ NO_PUSH_PRED */ x.v, (select x.v * 10 from db_root) v_times_10 from (select /*+ NO_MERGE */ s_gen.next_value v, c from t_src) x order by 1;
select s_gen.current_value from db_root;
drop serial s_gen;

evaluate 'Case 19: a derived table with NEXT_VALUE inner joined with another table on another column gives one value per row; result = (1, 100) (2, 200) (3, 300)';
create serial s_gen start with 1 nocache;
select x.v, x.v * 100 v_times_100 from (select s_gen.next_value v, c from t_src) x, t_left where t_left.c1 = x.c order by 1;
select s_gen.current_value from db_root;
drop serial s_gen;
create serial s_gen start with 1 nocache;
select /*+ NO_PUSH_PRED */ x.v, x.v * 100 v_times_100 from (select /*+ NO_MERGE */ s_gen.next_value v, c from t_src) x, t_left where t_left.c1 = x.c order by 1;
select s_gen.current_value from db_root;
drop serial s_gen;

-- the NO_MERGE hint keeps the derived table, so that the term with NEXT_VALUE could be pushed into it and read the six rows of t_dup;
-- each of its three rows has one partner in t_match, so the term that is not pushed runs three times whichever table the join reads first
evaluate 'Case 20: a term with NEXT_VALUE on an inner joined derived table is evaluated once per row of the join; result = (3, 3) (4, 4) (5, 5) and serial 3';
create serial s_gen start with 1 nocache;
select a.c, b.c from t_match a, (select /*+ NO_MERGE */ distinct c from t_dup) b where a.c = b.c and b.c >= s_gen.next_value order by 1;
select s_gen.current_value from db_root;
drop serial s_gen;
create serial s_gen start with 1 nocache;
select /*+ NO_PUSH_PRED */ a.c, b.c from t_match a, (select /*+ NO_MERGE */ distinct c from t_dup) b where a.c = b.c and b.c >= s_gen.next_value order by 1;
select s_gen.current_value from db_root;
drop serial s_gen;

drop table t_src, t_orders, t_keys, t_left, t_right, t_n1, t_n2, t_staging, t_dup, t_upd;
drop table t_del, t_match;
