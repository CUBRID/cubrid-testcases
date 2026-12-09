/**
 *  This test case verifies CBRD-27896: A derived table column made from NEXT_VALUE gives a different serial value at each reference
 *
 *  Before the fix, the query rewrite merged a derived table whose select list has a serial NEXT_VALUE into the
 *  main query, or pushed a main query term into it, and so copied serial_next_value to each place that reads the
 *  column: one row got as many serial values as the main query had references to the column. An unused NEXT_VALUE
 *  column was removed, so the serial did not advance at all. After the fix, an expression that can return a
 *  different value on each evaluation does not cross the derived table boundary: a derived table with a serial
 *  operator is not merged, a term that reads such a column or holds such an expression is not pushed, no term is
 *  pushed into a derived table whose select list has a NEXT_VALUE or a session variable assignment, and an unused
 *  NEXT_VALUE column is not removed. A NEXT_VALUE in a derived table is evaluated once per row of it.
 *  A NEXT_VALUE compared with an indexed column was a key of an index scan, evaluated once for the scan when the
 *  derived table was merged and once per row when it was not; it is no longer a key, so it is evaluated once per row.
 *  The same holds for a NEXT_VALUE or a session variable assignment inside the condition of IF, CASE or DECODE, or
 *  in an element of an IN list after the first one, which the check for a key did not look at.
 *
 *  Each query is followed by its twin with NO_MERGE and NO_PUSH_PRED hints, which take neither path, after the
 *  serial is created again: the two must print the same rows and leave the serial at the same value. In Case 17
 *  to Case 22 the twin runs the same query on t_src, which has the values of t_idx and no index.
 *
 *  Coverage:
 *    Case 1:  a generated key put into two columns of a row keeps one value
 *    Case 2:  a filter on a generated key sees the value that the row returns
 *    Case 3:  a NOT EXISTS check on a generated key checks the value that is inserted
 *    Case 4:  a term with NEXT_VALUE on an outer joined derived table is evaluated once per row
 *    Case 5:  a derived table on the preserved side of a LEFT JOIN gives one value per row of it
 *    Case 6:  a derived table with NEXT_VALUE in its WHERE clause is evaluated once per row of it
 *    Case 7:  a filter on a generated key keeps the value that the row returns, with an ORDER BY in the main query
 *    Case 8:  a generated key put into a select list column and an expression keeps one value
 *    Case 9:  a term with NEXT_VALUE on a DISTINCT derived table is evaluated once per row of it
 *    Case 10: an unused NEXT_VALUE column still advances the serial once per row
 *    Case 11: an unused NEXT_VALUE column next to a used column still advances the serial
 *    Case 12: a CURRENT_VALUE column of a derived table is read before the main query takes NEXT_VALUE
 *    Case 13: a view with NEXT_VALUE gives one value per row of it
 *    Case 14: a term on another column of a derived table with NEXT_VALUE does not stop the serial for the rows it removes
 *    Case 15: a term on another column of a derived table with a session variable assignment does not stop the assignment
 *    Case 16: a term with NEXT_VALUE on an indexed column is evaluated once per row, whether the derived table is merged
 *    Case 17: a NEXT_VALUE in the condition of IF compared with an indexed column is evaluated once per row
 *    Case 18: a NEXT_VALUE in the condition of a searched CASE compared with an indexed column is evaluated once per row
 *    Case 19: a NEXT_VALUE in the condition of a simple CASE compared with an indexed column is evaluated once per row
 *    Case 20: a NEXT_VALUE in the condition of DECODE compared with an indexed column is evaluated once per row
 *    Case 21: a NEXT_VALUE in the second element of an IN list on an indexed column is evaluated once per row
 *    Case 22: a session variable assignment in the condition of IF compared with an indexed column is evaluated once per row
 */

drop view if exists v_gen;
drop table if exists t_src, t_orders, t_keys, t_left, t_right, t_n1, t_n2, t_staging, t_dup, t_idx;
drop serial if exists s_gen;

create table t_src (c int);
insert into t_src values (1), (2), (3);
create table t_orders (id int primary key, code varchar (20));
create table t_keys (id int primary key);
create table t_left (c1 int);
insert into t_left values (1), (2), (3);
create table t_right (c3 int, c15 int, c4 varchar (10));
insert into t_right values (1, 1, 'x'), (2, 2, 'x'), (3, 3, 'x');
create table t_n1 (id int primary key, a int);
insert into t_n1 values (1, 1), (2, 1), (3, 1);
create table t_n2 (id int primary key, a int);
insert into t_n2 values (1, 1);
create table t_staging (name varchar (20));
insert into t_staging values ('kim'), ('lee'), ('park');
-- two rows for each value of c, so that a DISTINCT derived table has fewer rows than its table
create table t_dup (c int);
insert into t_dup values (1), (1), (2), (2), (3), (3);
-- an index on c, so that a term comparing c with a value could be a key of an index scan
create table t_idx (c int);
create index i_t_idx_c on t_idx (c);
insert into t_idx values (1), (2), (3);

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

evaluate 'Case 7: a filter on a generated key keeps the value that the row returns, with an ORDER BY in the main query; result = (2, lee) (3, park)';
create serial s_gen start with 1 nocache;
select v.new_id, v.name from (select /*+ NO_MERGE */ s_gen.next_value new_id, name from t_staging) v where v.new_id > 1 order by v.name;
select s_gen.current_value from db_root;
drop serial s_gen;
create serial s_gen start with 1 nocache;
select /*+ NO_PUSH_PRED */ v.new_id, v.name from (select /*+ NO_MERGE */ s_gen.next_value new_id, name from t_staging) v where v.new_id > 1 order by v.name;
select s_gen.current_value from db_root;
drop serial s_gen;

evaluate 'Case 8: a generated key put into a select list column and an expression keeps one value; result = (1, C-1) (2, C-2) (3, C-3)';
create serial s_gen start with 1 nocache;
select v.new_id, 'C-' || v.new_id code, v.name from (select s_gen.next_value new_id, name from t_staging) v order by v.name;
select s_gen.current_value from db_root;
drop serial s_gen;
create serial s_gen start with 1 nocache;
select /*+ NO_PUSH_PRED */ v.new_id, 'C-' || v.new_id code, v.name from (select /*+ NO_MERGE */ s_gen.next_value new_id, name from t_staging) v order by v.name;
select s_gen.current_value from db_root;
drop serial s_gen;

-- a term pushed into a DISTINCT derived table goes to its WHERE clause, which reads the six rows of t_dup, not the three distinct rows
evaluate 'Case 9: a term with NEXT_VALUE on a DISTINCT derived table is evaluated once per row of it; result = 1, 2, 3 and serial 3';
create serial s_gen start with 1 nocache;
select x.c from (select /*+ NO_MERGE */ distinct c from t_dup) x where x.c >= s_gen.next_value order by 1;
select s_gen.current_value from db_root;
drop serial s_gen;
create serial s_gen start with 1 nocache;
select /*+ NO_PUSH_PRED */ x.c from (select /*+ NO_MERGE */ distinct c from t_dup) x where x.c >= s_gen.next_value order by 1;
select s_gen.current_value from db_root;
drop serial s_gen;

evaluate 'Case 10: an unused NEXT_VALUE column still advances the serial once per row; result = serial 3';
create serial s_gen start with 1 nocache;
select count (*) from (select s_gen.next_value v from t_src) x;
select s_gen.current_value from db_root;
drop serial s_gen;
create serial s_gen start with 1 nocache;
select /*+ NO_PUSH_PRED */ count (*) from (select /*+ NO_MERGE */ s_gen.next_value v from t_src) x;
select s_gen.current_value from db_root;
drop serial s_gen;

evaluate 'Case 11: an unused NEXT_VALUE column next to a used column still advances the serial; result = 1, 2, 3 and serial 3';
create serial s_gen start with 1 nocache;
select x.c from (select c, s_gen.next_value v from t_src) x order by 1;
select s_gen.current_value from db_root;
drop serial s_gen;
create serial s_gen start with 1 nocache;
select /*+ NO_PUSH_PRED */ x.c from (select /*+ NO_MERGE */ c, s_gen.next_value v from t_src) x order by 1;
select s_gen.current_value from db_root;
drop serial s_gen;

-- the serial is taken once before the case, so that CURRENT_VALUE reads 1 before the main query takes 2, 3 and 4
evaluate 'Case 12: a CURRENT_VALUE column of a derived table is read before the main query takes NEXT_VALUE; result = 1, 2, 3';
create serial s_gen start with 1 nocache;
select s_gen.next_value from db_root;
select x.c, s_gen.next_value - x.cur nv_minus_cur from (select c, s_gen.current_value cur from t_src) x order by 1;
select s_gen.current_value from db_root;
drop serial s_gen;
create serial s_gen start with 1 nocache;
select s_gen.next_value from db_root;
select /*+ NO_PUSH_PRED */ x.c, s_gen.next_value - x.cur nv_minus_cur from (select /*+ NO_MERGE */ c, s_gen.current_value cur from t_src) x order by 1;
select s_gen.current_value from db_root;
drop serial s_gen;

evaluate 'Case 13: a view with NEXT_VALUE gives one value per row of it; result = (1, 1) (2, 2) (3, 3)';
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

-- a term pushed into the derived table would remove rows before the NEXT_VALUE in its select list is evaluated
evaluate 'Case 14: a term on another column of a derived table with NEXT_VALUE does not stop the serial for the rows it removes; result = 2, 3 and serial 3';
create serial s_gen start with 1 nocache;
select x.c from (select c, s_gen.next_value v from t_src) x where x.c > 1 order by 1;
select s_gen.current_value from db_root;
drop serial s_gen;
create serial s_gen start with 1 nocache;
select /*+ NO_PUSH_PRED */ x.c from (select /*+ NO_MERGE */ c, s_gen.next_value v from t_src) x where x.c > 1 order by 1;
select s_gen.current_value from db_root;
drop serial s_gen;

evaluate 'Case 15: a term on another column of a derived table with a session variable assignment does not stop the assignment; result = 2, 3 and @cnt 3';
set @cnt = 0;
select x.c from (select c, (@cnt := @cnt + 1) as n from t_src) x where x.c > 1 order by 1;
select @cnt from db_root;
set @cnt = 0;
select /*+ NO_PUSH_PRED */ x.c from (select /*+ NO_MERGE */ c, (@cnt := @cnt + 1) as n from t_src) x where x.c > 1 order by 1;
select @cnt from db_root;
drop variable @cnt;

-- the term holds for every row whatever the serial gives, so the rows do not depend on the order of the scan
evaluate 'Case 16: a term with NEXT_VALUE on an indexed column is evaluated once per row, whether the derived table is merged; result = 3 and serial 3';
create serial s_gen start with 1 nocache;
select count (*) from (select c from t_idx) x where x.c >= s_gen.next_value - 10;
select s_gen.current_value from db_root;
drop serial s_gen;
create serial s_gen start with 1 nocache;
select /*+ NO_PUSH_PRED */ count (*) from (select /*+ NO_MERGE */ c from t_idx) x where x.c >= s_gen.next_value - 10;
select s_gen.current_value from db_root;
drop serial s_gen;

evaluate 'Case 17: a NEXT_VALUE in the condition of IF compared with an indexed column is evaluated once per row; result = 2 and serial 3';
create serial s_gen start with 1 nocache;
select count (*) from t_idx where c <= if (s_gen.next_value <= 2, 10, 0);
select s_gen.current_value from db_root;
drop serial s_gen;
create serial s_gen start with 1 nocache;
select count (*) from t_src where c <= if (s_gen.next_value <= 2, 10, 0);
select s_gen.current_value from db_root;
drop serial s_gen;

evaluate 'Case 18: a NEXT_VALUE in the condition of a searched CASE compared with an indexed column is evaluated once per row; result = 2 and serial 3';
create serial s_gen start with 1 nocache;
select count (*) from t_idx where c <= case when s_gen.next_value <= 2 then 10 else 0 end;
select s_gen.current_value from db_root;
drop serial s_gen;
create serial s_gen start with 1 nocache;
select count (*) from t_src where c <= case when s_gen.next_value <= 2 then 10 else 0 end;
select s_gen.current_value from db_root;
drop serial s_gen;

evaluate 'Case 19: a NEXT_VALUE in the condition of a simple CASE compared with an indexed column is evaluated once per row; result = 2 and serial 3';
create serial s_gen start with 1 nocache;
select count (*) from t_idx where c <= case s_gen.next_value when 3 then 0 else 10 end;
select s_gen.current_value from db_root;
drop serial s_gen;
create serial s_gen start with 1 nocache;
select count (*) from t_src where c <= case s_gen.next_value when 3 then 0 else 10 end;
select s_gen.current_value from db_root;
drop serial s_gen;

evaluate 'Case 20: a NEXT_VALUE in the condition of DECODE compared with an indexed column is evaluated once per row; result = 2 and serial 3';
create serial s_gen start with 1 nocache;
select count (*) from t_idx where c <= decode (s_gen.next_value, 3, 0, 10);
select s_gen.current_value from db_root;
drop serial s_gen;
create serial s_gen start with 1 nocache;
select count (*) from t_src where c <= decode (s_gen.next_value, 3, 0, 10);
select s_gen.current_value from db_root;
drop serial s_gen;

evaluate 'Case 21: a NEXT_VALUE in the second element of an IN list on an indexed column is evaluated once per row; result = 3 and serial 3';
create serial s_gen start with 1 nocache;
select count (*) from t_idx where c in (0, s_gen.next_value);
select s_gen.current_value from db_root;
drop serial s_gen;
create serial s_gen start with 1 nocache;
select count (*) from t_src where c in (0, s_gen.next_value);
select s_gen.current_value from db_root;
drop serial s_gen;

evaluate 'Case 22: a session variable assignment in the condition of IF compared with an indexed column is evaluated once per row; result = 2 and @v 3';
set @v = 0;
select count (*) from t_idx where c <= if ((@v := @v + 1) <= 2, 10, 0);
select @v from db_root;
set @v = 0;
select count (*) from t_src where c <= if ((@v := @v + 1) <= 2, 10, 0);
select @v from db_root;
drop variable @v;

drop table t_src, t_orders, t_keys, t_left, t_right, t_n1, t_n2, t_staging, t_dup, t_idx;
