/**
 *  This test case verifies CBRD-28123: The ORDER BY of a view is still applied when the view is counted or wrapped in a derived table, where it cannot change the result
 *
 *  A view that is not merged, such as a UNION ALL view, stays a derived table with its ORDER BY.
 *  The ORDER BY of such a derived table is now removed when the query that reads it cannot show the order:
 *  it aggregates, groups, removes duplicates or sorts by itself. The trace shows whether the ORDER BY sort runs,
 *  and each query is followed by its twin on the same view without ORDER BY.
 *  The ORDER BY stays when the order can reach the result or the stored rows.
 *  It also stays in a derived table that has an aggregate function and no GROUP BY, which returns at most one row.
 *
 *  Coverage:
 *    Case 1:  COUNT over a UNION ALL view does not sort the view
 *    Case 2:  a derived table over the view in a LEFT OUTER JOIN under an outer ORDER BY does not sort the view
 *    Case 3:  GROUP BY, DISTINCT and order-insensitive aggregates over the view do not sort it
 *    Case 4:  a UNION derived table and a GROUP BY derived table ordered by a column it does not select are not sorted
 *    Case 5:  the rows of the view returned as they come keep the order of the view
 *    Case 6:  GROUP_CONCAT, ROWNUM and a column outside the GROUP BY keep the order of the view
 *    Case 7:  a serial in the outer query keeps the order of the view
 *    Case 8:  INSERT ... SELECT ... ORDER BY into an AUTO_INCREMENT column keeps the order of the view
 *    Case 9:  a derived table with an analytic function keeps its ORDER BY
 *    Case 10: a derived table with the NO_MERGE hint keeps its ORDER BY as written
 *    Case 11: ON DUPLICATE KEY UPDATE that reads a column of the view stores the value that the order of the view gives
 *    Case 12: ON DUPLICATE KEY UPDATE that does not read the view leaves the view unsorted
 *    Case 13: a subquery that reads a column of the view outside the GROUP BY, or beside a COUNT, keeps the order of the view
 *    Case 14: a subquery that reads a GROUP BY key or no column of the view, or is inside an aggregate, leaves the view unsorted
 *    Case 15: MERGE that inserts the rows of an ordered derived table into an AUTO_INCREMENT column keeps the order of the view
 *    Case 16: UPDATE and DELETE that read a derived table with its own ORDER BY keep the order of the view below it
 *    Case 17: a subquery of INSERT or UPDATE on a table with a BEFORE trigger keeps the order of the view below a derived table with its own ORDER BY
 *    Case 18: a derived table that numbers its rows with ROWNUM or a serial keeps its ORDER BY
 *    Case 19: RANDOM with a fixed seed in the outer query keeps the order of the view
 *    Case 20: a serial in the arguments of TABLE or JSON_TABLE keeps the order of the view
 *    Case 21: SUM over a SEQUENCE concatenates the elements in the order of the view, and a numeric SUM over the same view does not sort it
 *    Case 22: HAVING that reads a column outside the GROUP BY keeps the order of the view
 *    Case 23: a derived table with an aggregate function only in its ORDER BY does not share a cached plan with the same query without the ORDER BY
 */
drop view if exists v_ord;
drop view if exists v_noord;
drop view if exists v_asc;
drop view if exists v_seq_desc;
drop view if exists v_seq_asc;
drop table if exists t_left;
drop table if exists t_right;
drop table if exists t_key;
drop table if exists t_log;
drop table if exists t_dup;
drop table if exists t_val;
drop table if exists t_seq;
drop table if exists t_one;
drop table if exists t_three;
drop serial if exists s_ord;

create table t_left (id int primary key, g int, nm varchar(20));
create table t_right (id int primary key, g int, nm varchar(20));
create table t_key (k int primary key, id int);
insert into t_left values (1, 1, 'a1'), (2, 1, 'a2'), (3, 2, 'a3'), (4, 2, 'a4'), (5, 3, 'a5');
insert into t_right values (11, 1, 'b1'), (12, 2, 'b2'), (13, 3, 'b3'), (14, 3, 'b4');
insert into t_key values (1, 1), (2, 12), (3, 5), (4, 99);
create view v_ord (id, g, nm) as select id, g, nm from t_left union all select id, g, nm from t_right order by id desc;
create view v_noord (id, g, nm) as select id, g, nm from t_left union all select id, g, nm from t_right;

-- every query compiles its own plan so that the trace shows the plan of that query
set trace on;

evaluate 'Case 1: COUNT over a UNION ALL view does not sort the view';
select /*+ recompile */ count(*) from v_ord;
show trace;
select /*+ recompile */ count(*) from v_noord;
show trace;

evaluate 'Case 2: a derived table over the view in a LEFT OUTER JOIN under an outer ORDER BY does not sort the view';
select /*+ recompile */ k.k, d.nm from t_key k left outer join (select id, nm from v_ord) d on k.id = d.id order by k.k desc;
show trace;
select /*+ recompile */ k.k, d.nm from t_key k left outer join (select id, nm from v_noord) d on k.id = d.id order by k.k desc;
show trace;

evaluate 'Case 3: GROUP BY, DISTINCT and order-insensitive aggregates over the view do not sort it';
select /*+ recompile */ g, count(*), sum(id), min(nm), max(nm) from v_ord group by g order by g;
show trace;
select /*+ recompile */ g, count(*), sum(id), min(nm), max(nm) from v_noord group by g order by g;
show trace;
select /*+ recompile */ distinct g from v_ord order by g;
show trace;
select /*+ recompile */ distinct g from v_noord order by g;
show trace;

evaluate 'Case 4: a UNION derived table and a GROUP BY derived table ordered by a column it does not select are not sorted';
select /*+ recompile */ count(*), sum(id) from (select id from t_left union all select id from t_right order by 1 desc) x;
show trace;
select /*+ recompile */ count(*), sum(id) from (select id from t_left union all select id from t_right) x;
show trace;
select /*+ recompile */ x.* from (select g, count(*) c from t_left group by g order by max(id) desc) x order by 1;
show trace;
select /*+ recompile */ x.* from (select g, count(*) c from t_left group by g) x order by 1;
show trace;

evaluate 'Case 5: the rows of the view returned as they come keep the order of the view';
select /*+ recompile */ id, g from v_ord;
show trace;

evaluate 'Case 6: GROUP_CONCAT, ROWNUM and a column outside the GROUP BY keep the order of the view';
select /*+ recompile */ group_concat(id) from v_ord;
show trace;
select /*+ recompile */ sum(id) from v_ord where rownum <= 3;
show trace;
select /*+ recompile */ g, nm from v_ord group by g order by g;
show trace;

evaluate 'Case 7: a serial in the outer query keeps the order of the view';
create serial s_ord;
select /*+ recompile */ id, s_ord.next_value from v_ord order by id;
show trace;
drop serial s_ord;

evaluate 'Case 8: INSERT ... SELECT ... ORDER BY into an AUTO_INCREMENT column keeps the order of the view';
create table t_log (seq int auto_increment primary key, id int, g int);
insert into t_log (id, g) select id, g from v_ord order by g;
select seq, id, g from t_log order by seq;

evaluate 'Case 9: a derived table with an analytic function keeps its ORDER BY';
select /*+ recompile */ count(*), sum(rn) from (select id, nm, g, row_number() over (partition by g) rn from t_left order by g) x;
show trace;
select /*+ recompile */ rn from (select id, nm, g, row_number() over (partition by g order by id) rn from t_left order by g) x order by 1;
show trace;

evaluate 'Case 10: a derived table with the NO_MERGE hint keeps its ORDER BY as written';
select /*+ recompile */ count(*), sum(x.id) from (select /*+ NO_MERGE */ id from v_ord order by id) x;
show trace;
select /*+ recompile */ count(*), sum(x.id) from (select /*+ NO_MERGE */ id from v_noord order by id) x;
show trace;

-- the view has 9 rows, so the row of COUNT meets the key 9 of t_dup and the rows of GROUP BY meet the keys 1, 2 and 3
evaluate 'Case 11: ON DUPLICATE KEY UPDATE that reads a column of the view stores the value that the order of the view gives';
create view v_asc (id, g, nm) as select id, g, nm from t_left union all select id, g, nm from t_right order by id;
create table t_dup (k int primary key, x int);
insert into t_dup values (1, 0), (2, 0), (3, 0), (9, 0);
insert into t_dup (k) select count(*) from v_ord on duplicate key update x = v_ord.id;
select k, x from t_dup order by k;
insert into t_dup (k) select count(*) from v_asc on duplicate key update x = v_asc.id;
select k, x from t_dup order by k;
insert into t_dup (k) select g from v_ord group by g on duplicate key update x = v_ord.id;
select k, x from t_dup order by k;
insert into t_dup (k) select g from v_asc group by g on duplicate key update x = v_asc.id;
select k, x from t_dup order by k;

evaluate 'Case 12: ON DUPLICATE KEY UPDATE that does not read the view leaves the view unsorted';
insert into t_dup (k) select /*+ recompile */ count(*) from v_ord on duplicate key update x = x + 100;
show trace;
select k, x from t_dup order by k;

-- v_asc of Case 11 has the rows of v_ord in the opposite order
evaluate 'Case 13: a subquery that reads a column of the view outside the GROUP BY, or beside a COUNT, keeps the order of the view';
select /*+ recompile */ g, (select v_ord.id from db_root) x from v_ord group by g order by g;
show trace;
select /*+ recompile */ g, (select v_asc.id from db_root) x from v_asc group by g order by g;
show trace;
select /*+ recompile */ g from v_ord group by g having (select v_ord.id from db_root) > 10 order by g;
show trace;
select /*+ recompile */ g from v_asc group by g having (select v_asc.id from db_root) > 10 order by g;
show trace;
select /*+ recompile */ count(*) from v_ord having count(*) > (select min(v_ord.id) from db_root);
show trace;
select /*+ recompile */ count(*) from v_asc having count(*) > (select min(v_asc.id) from db_root);
show trace;

evaluate 'Case 14: a subquery that reads a GROUP BY key or no column of the view, or is inside an aggregate, leaves the view unsorted';
select /*+ recompile */ g, (select max(k.id) from t_key k where k.k <= v_ord.g) x from v_ord group by g order by g;
show trace;
select /*+ recompile */ g, (select max(k.id) from t_key k) x from v_ord group by g order by g;
show trace;
select /*+ recompile */ g, sum((select v_ord.id from db_root)) x from v_ord group by g order by g;
show trace;

evaluate 'Case 15: MERGE that inserts the rows of an ordered derived table into an AUTO_INCREMENT column keeps the order of the view';
truncate table t_log;
merge into t_log l using (select id, g from v_ord order by g) s on (l.id = s.id) when not matched then insert (id, g) values (s.id, s.g);
select seq, id, g from t_log order by seq;
truncate table t_log;
merge into t_log l using (select id, g from v_asc order by g) s on (l.id = s.id) when not matched then insert (id, g) values (s.id, s.g);
select seq, id, g from t_log order by seq;

-- v_asc of Case 11 has the rows of v_ord in the opposite order, and rows with the same g keep that order below the ORDER BY g
evaluate 'Case 16: UPDATE and DELETE that read a derived table with its own ORDER BY keep the order of the view below it';
create table t_val (k int primary key, x int, s varchar(100)) dont_reuse_oid;
insert into t_val values (1, 0, ''), (2, 0, ''), (3, 0, '');
update t_val t inner join (select /*+ NO_MERGE */ id, g from v_ord order by g) q on t.k = q.g set t.x = q.id;
select k, x from t_val order by k;
update t_val t inner join (select /*+ NO_MERGE */ id, g from v_asc order by g) q on t.k = q.g set t.x = q.id;
select k, x from t_val order by k;
update t_val set s = (select group_concat(q.id) from (select id, g from v_ord order by g) q);
select k, s from t_val order by k;
update t_val set s = (select group_concat(q.id) from (select id, g from v_asc order by g) q);
select k, s from t_val order by k;
truncate table t_log;
insert into t_log (id, g) select id, g from t_left;
delete from t_log where id = (select sum(q.id) from (select id, g from v_ord order by g) q where rownum <= 1) - 10;
select id from t_log order by id;
delete from t_log where id = (select sum(q.id) from (select id, g from v_asc order by g) q where rownum <= 1) + 1;
select id from t_log order by id;

evaluate 'Case 17: a subquery of INSERT or UPDATE on a table with a BEFORE trigger keeps the order of the view below a derived table with its own ORDER BY';
create trigger tr_val_ins before insert on t_val if new.k < 0 execute reject;
create trigger tr_val_upd before update on t_val if new.k < 0 execute reject;
insert into t_val values (4, 0, (select group_concat(q.id) from (select id, g from v_ord order by g) q));
insert into t_val values (5, 0, (select group_concat(q.id) from (select id, g from v_asc order by g) q));
update t_val set s = (select group_concat(q.id) from (select id, g from v_ord order by g) q) where k = 1;
update t_val set s = (select group_concat(q.id) from (select id, g from v_asc order by g) q) where k = 2;
select k, s from t_val where k <> 3 order by k;
drop trigger tr_val_ins;
drop trigger tr_val_upd;

evaluate 'Case 18: a derived table that numbers its rows with ROWNUM or a serial keeps its ORDER BY';
select /*+ recompile */ x.id from (select id from t_left where rownum <= 3 order by id desc) x order by x.id;
show trace;
select /*+ recompile */ x.id, x.rn from (select id, rownum rn from t_left order by id desc) x order by x.id;
show trace;
create serial s_ord;
select /*+ recompile */ x.id, x.sn from (select id, s_ord.next_value sn from t_left order by id desc) x order by x.id;
show trace;
drop serial s_ord;

evaluate 'Case 19: RANDOM with a fixed seed in the outer query keeps the order of the view';
select /*+ recompile */ g, max(random(1)) >= 0 from v_ord group by g order by g;
show trace;

evaluate 'Case 20: a serial in the arguments of TABLE or JSON_TABLE keeps the order of the view';
create serial s_ord;
select /*+ recompile */ v.id, x.sn from v_ord v, table({s_ord.next_value + 0 * v.id}) x(sn) order by v.id;
show trace;
drop serial s_ord;
create serial s_ord;
select /*+ recompile */ v.id, x.sn from v_ord v, json_table(concat('[', s_ord.next_value + 0 * v.id, ']'), '$[*]' columns (sn int path '$')) x order by v.id;
show trace;
drop serial s_ord;

-- the rows of each group are stored in neither the order of v_seq_desc nor that of v_seq_asc
evaluate 'Case 21: SUM over a SEQUENCE concatenates the elements in the order of the view, and a numeric SUM over the same view does not sort it';
create table t_seq (id int primary key, g int, sq sequence(int));
insert into t_seq values (2, 1, {20}), (4, 2, {40}), (1, 1, {10}), (3, 2, {30}), (6, 1, {60}), (5, 2, {50});
create view v_seq_desc (id, g, sq) as select id, g, sq from t_seq where g = 1 union all select id, g, sq from t_seq where g = 2 order by id desc;
create view v_seq_asc (id, g, sq) as select id, g, sq from t_seq where g = 1 union all select id, g, sq from t_seq where g = 2 order by id;
select /*+ recompile */ sum(sq) from v_seq_desc;
show trace;
select /*+ recompile */ sum(sq) from v_seq_asc;
show trace;
select /*+ recompile */ g, sum(sq) from v_seq_desc group by g order by g;
show trace;
select /*+ recompile */ g, sum(sq) from v_seq_asc group by g order by g;
show trace;
prepare q_seq from 'select /*+ recompile */ sum(sq + ?) from v_seq_desc';
execute q_seq using {7};
show trace;
deallocate prepare q_seq;
prepare q_seq from 'select /*+ recompile */ sum(sq + ?) from v_seq_asc';
execute q_seq using {7};
show trace;
deallocate prepare q_seq;
select /*+ recompile */ sum(id) from v_seq_desc;
show trace;
select /*+ recompile */ g, sum(id) from v_seq_desc group by g order by g;
show trace;

evaluate 'Case 22: HAVING that reads a column outside the GROUP BY keeps the order of the view';
select /*+ recompile */ g from v_ord group by g having id > 2 order by g;
show trace;
select /*+ recompile */ g from v_asc group by g having id > 2 order by g;
show trace;

-- no recompile hint: the second query of a pair must not get the cached plan of the first
-- the second pair names the derived table y, so it does not find the plans of the first pair
evaluate 'Case 23: a derived table with an aggregate function only in its ORDER BY does not share a cached plan with the same query without the ORDER BY; result = 1, 3, 3, 1';
create table t_one (id int);
create table t_three (id int);
insert into t_one values (1);
insert into t_three values (1), (2), (3);
select count(x.c) from t_one t left outer join (select 1 c from t_three order by sum(id)) x on t.id = x.c;
show trace;
select count(x.c) from t_one t left outer join (select 1 c from t_three) x on t.id = x.c;
show trace;
select count(y.c) from t_one t left outer join (select 1 c from t_three) y on t.id = y.c;
show trace;
select count(y.c) from t_one t left outer join (select 1 c from t_three order by sum(id)) y on t.id = y.c;
show trace;

set trace off;
drop table t_one;
drop table t_three;
drop view v_seq_desc;
drop view v_seq_asc;
drop table t_seq;
drop table t_val;
drop table t_dup;
drop table t_log;
drop view v_asc;
drop view v_ord;
drop view v_noord;
drop table t_left;
drop table t_right;
drop table t_key;
