/**
 *  This test case verifies CBRD-28861: find the range or list partition of a row by a binary search
 *
 *  A range table with 8 or more partitions, and a list table with 2 or more partitions and 8 or more
 *  non-NULL values, now find the partition of an inserted row with a binary search over a sorted lookup
 *  instead of comparing the partitions one by one. The lookup must pick the same partition, and fail
 *  the same way, as the linear search did. A debug build also checks each pick of the lookup against
 *  the linear search with an assert.
 *
 *  The partition of each row prints as the name of the partition that a PARTITION clause reads it from.
 *  Each INSERT ... SELECT inserts more than 16 rows, so the lookup is used also where a transaction
 *  builds its own after 16 searches (after a DDL of the table in the same transaction).
 *
 *  Coverage:
 *    Case 1:  range of 10 partitions with MAXVALUE - single rows on and around every bound, INT min and max, NULL
 *    Case 2:  range without MAXVALUE - a key above the last bound fails, a key below it is placed
 *    Case 3:  range - INSERT SELECT of 2000 rows, per partition result equals the bounds computed by CASE
 *    Case 4:  list of 13 values with a NULL partition - every value, NULL, a value of no partition fails
 *    Case 5:  list without a NULL partition - NULL fails, the listed values are placed
 *    Case 6:  list on a utf8_en_ci string key - other letter case is placed, trailing spaces and values of no partition fail
 *    Case 7:  range - REORGANIZE and DROP PARTITION then INSERT in the same transaction, after rollback and commit
 *    Case 8:  list - ADD PARTITION then INSERT in the same transaction, then commit
 *    Case 9:  range and list - UPDATE of the key moves rows to the partition of the new key
 */

drop table if exists t_src, t_rng, t_rng_nomax, t_lst, t_lst_nonull, t_lst_str, t_ddl;

-- 2000 rows: k spreads over every partition of t_rng and t_ddl, g over every value of t_lst
create table t_src (id int, k int, g int);
insert into t_src select rownum, mod (rownum * 37, 1500) - 300, mod (rownum, 13) from db_class a, db_class b, db_class c limit 2000;
select count(*), min (k), max (k), count (distinct k), count (distinct g) from t_src;

-- 10 partitions, 8 or more: the lookup is built
create table t_rng (id int, k int) partition by range (k) (
  partition p0 values less than (-100),
  partition p1 values less than (0),
  partition p2 values less than (10),
  partition p3 values less than (20),
  partition p4 values less than (30),
  partition p5 values less than (40),
  partition p6 values less than (50),
  partition p7 values less than (100),
  partition p8 values less than (1000),
  partition p9 values less than maxvalue);

evaluate 'Case 1: range of 10 partitions with MAXVALUE - single rows on and around every bound, INT min and max, NULL';
insert into t_rng values (1, -2147483648);
insert into t_rng values (2, -101);
insert into t_rng values (3, -100);
insert into t_rng values (4, -1);
insert into t_rng values (5, 0);
insert into t_rng values (6, 9);
insert into t_rng values (7, 10);
insert into t_rng values (8, 19);
insert into t_rng values (9, 20);
insert into t_rng values (10, 29);
insert into t_rng values (11, 30);
insert into t_rng values (12, 39);
insert into t_rng values (13, 40);
insert into t_rng values (14, 49);
insert into t_rng values (15, 50);
insert into t_rng values (16, 99);
insert into t_rng values (17, 100);
insert into t_rng values (18, 999);
insert into t_rng values (19, 1000);
insert into t_rng values (20, 2147483647);
insert into t_rng values (21, null);
select 'p0' pn, id, k from t_rng partition (p0)
union all select 'p1', id, k from t_rng partition (p1)
union all select 'p2', id, k from t_rng partition (p2)
union all select 'p3', id, k from t_rng partition (p3)
union all select 'p4', id, k from t_rng partition (p4)
union all select 'p5', id, k from t_rng partition (p5)
union all select 'p6', id, k from t_rng partition (p6)
union all select 'p7', id, k from t_rng partition (p7)
union all select 'p8', id, k from t_rng partition (p8)
union all select 'p9', id, k from t_rng partition (p9)
order by 1, 2;

-- 9 partitions without MAXVALUE: the last bound is 1000
create table t_rng_nomax (id int, k int) partition by range (k) (
  partition p0 values less than (-100),
  partition p1 values less than (0),
  partition p2 values less than (10),
  partition p3 values less than (20),
  partition p4 values less than (30),
  partition p5 values less than (40),
  partition p6 values less than (50),
  partition p7 values less than (100),
  partition p8 values less than (1000));

evaluate 'Case 2: range without MAXVALUE - a key above the last bound fails, a key below it is placed';
-- error expected (no partition): 1000 and INT max are not below the last bound
insert into t_rng_nomax values (1, 1000);
insert into t_rng_nomax values (2, 2147483647);
insert into t_rng_nomax values (3, 999);
insert into t_rng_nomax values (4, -2147483648);
select 'p0' pn, id, k from t_rng_nomax partition (p0)
union all select 'p8', id, k from t_rng_nomax partition (p8)
order by 1, 2;
select count(*) from t_rng_nomax;

evaluate 'Case 3: range - INSERT SELECT of 2000 rows, per partition result equals the bounds computed by CASE';
truncate table t_rng;
insert into t_rng select id, k from t_src;
select pn, count(*), min (k), max (k), sum (k) from (
  select 'p0' pn, k from t_rng partition (p0)
  union all select 'p1', k from t_rng partition (p1)
  union all select 'p2', k from t_rng partition (p2)
  union all select 'p3', k from t_rng partition (p3)
  union all select 'p4', k from t_rng partition (p4)
  union all select 'p5', k from t_rng partition (p5)
  union all select 'p6', k from t_rng partition (p6)
  union all select 'p7', k from t_rng partition (p7)
  union all select 'p8', k from t_rng partition (p8)
  union all select 'p9', k from t_rng partition (p9)) x
group by pn order by pn;
-- the twin: the same rows of t_src grouped by the bounds of t_rng, with no partition search
select pn, count(*), min (k), max (k), sum (k) from (
  select case when k < -100 then 'p0' when k < 0 then 'p1' when k < 10 then 'p2' when k < 20 then 'p3'
              when k < 30 then 'p4' when k < 40 then 'p5' when k < 50 then 'p6' when k < 100 then 'p7'
              when k < 1000 then 'p8' else 'p9' end pn, k
  from t_src) x
group by pn order by pn;

-- 5 partitions and 13 non-NULL values: the lookup is built
create table t_lst (id int, g int) partition by list (g) (
  partition pa values in (null, 0, 1),
  partition pb values in (2, 3, 4),
  partition pc values in (5, 6, 7),
  partition pd values in (8, 9, 10),
  partition pe values in (11, 12));

evaluate 'Case 4: list of 13 values with a NULL partition - every value, NULL, a value of no partition fails';
insert into t_lst select id, g from t_src where id <= 26;
insert into t_lst values (101, null);
-- error expected (no partition): 13 and -1 are in no list
insert into t_lst values (102, 13);
insert into t_lst values (103, -1);
select 'pa' pn, id, g from t_lst partition (pa)
union all select 'pb', id, g from t_lst partition (pb)
union all select 'pc', id, g from t_lst partition (pc)
union all select 'pd', id, g from t_lst partition (pd)
union all select 'pe', id, g from t_lst partition (pe)
order by 1, 2;

-- 4 partitions and 10 values, none of them NULL
create table t_lst_nonull (id int, g int) partition by list (g) (
  partition pa values in (0, 1),
  partition pb values in (2, 3, 4),
  partition pc values in (5, 6, 7),
  partition pd values in (8, 9, 10));

evaluate 'Case 5: list without a NULL partition - NULL fails, the listed values are placed';
-- error expected (no partition): no partition lists NULL
insert into t_lst_nonull values (1, null);
insert into t_lst_nonull select id, g from t_src where id <= 26 and g <= 10;
select 'pa' pn, id, g from t_lst_nonull partition (pa)
union all select 'pb', id, g from t_lst_nonull partition (pb)
union all select 'pc', id, g from t_lst_nonull partition (pc)
union all select 'pd', id, g from t_lst_nonull partition (pd)
order by 1, 2;

-- 3 partitions and 9 values under a case-insensitive collation
create table t_lst_str (id int, s varchar(10) collate utf8_en_ci) partition by list (s) (
  partition px values in ('a', 'b', 'c'),
  partition py values in ('d', 'e', 'f'),
  partition pz values in ('g', 'h', 'i'));

evaluate 'Case 6: list on a utf8_en_ci string key - other letter case is placed, trailing spaces and values of no partition fail';
insert into t_lst_str values (1, 'a');
insert into t_lst_str values (2, 'B');
-- error expected (no partition): trailing spaces make a value that no list has, as with the linear search
insert into t_lst_str values (3, 'c  ');
insert into t_lst_str values (4, 'D');
insert into t_lst_str values (5, 'e');
-- error expected (no partition): trailing space, as above
insert into t_lst_str values (6, 'F ');
insert into t_lst_str values (7, 'g');
insert into t_lst_str values (8, 'H');
insert into t_lst_str values (9, 'i');
-- error expected (no partition): j and ab are in no list
insert into t_lst_str values (10, 'j');
insert into t_lst_str values (11, 'ab');
select 'px' pn, id, s from t_lst_str partition (px)
union all select 'py', id, s from t_lst_str partition (py)
union all select 'pz', id, s from t_lst_str partition (pz)
order by 1, 2;

create table t_ddl (id int, k int) partition by range (k) (
  partition p0 values less than (0),
  partition p1 values less than (100),
  partition p2 values less than (200),
  partition p3 values less than (300),
  partition p4 values less than (400),
  partition p5 values less than (500),
  partition p6 values less than (600),
  partition p7 values less than (700),
  partition p8 values less than maxvalue);

evaluate 'Case 7: range - REORGANIZE and DROP PARTITION then INSERT in the same transaction, after rollback and commit';
autocommit off;
-- 7-1: reorganize p8, insert, then roll the whole transaction back
alter table t_ddl reorganize partition p8 into (partition p8a values less than (1000), partition p8b values less than maxvalue);
insert into t_ddl select id, k from t_src where id <= 40;
select pn, count(*), min (k), max (k) from (
  select 'p0' pn, k from t_ddl partition (p0)
  union all select 'p1', k from t_ddl partition (p1)
  union all select 'p2', k from t_ddl partition (p2)
  union all select 'p3', k from t_ddl partition (p3)
  union all select 'p4', k from t_ddl partition (p4)
  union all select 'p5', k from t_ddl partition (p5)
  union all select 'p6', k from t_ddl partition (p6)
  union all select 'p7', k from t_ddl partition (p7)
  union all select 'p8a', k from t_ddl partition (p8a)
  union all select 'p8b', k from t_ddl partition (p8b)) x
group by pn order by pn;
rollback;
select partition_name, partition_values from db_partition where class_name = 't_ddl' order by partition_name;
select count(*) from t_ddl;
-- 7-2: drop p3 (keys 200 to 299 go to p4 from now on), insert, then commit
alter table t_ddl drop partition p3;
insert into t_ddl select id, k from t_src where id <= 40;
select pn, count(*), min (k), max (k) from (
  select 'p0' pn, k from t_ddl partition (p0)
  union all select 'p1', k from t_ddl partition (p1)
  union all select 'p2', k from t_ddl partition (p2)
  union all select 'p4', k from t_ddl partition (p4)
  union all select 'p5', k from t_ddl partition (p5)
  union all select 'p6', k from t_ddl partition (p6)
  union all select 'p7', k from t_ddl partition (p7)
  union all select 'p8', k from t_ddl partition (p8)) x
group by pn order by pn;
commit;
-- 7-3: a new transaction inserts the next rows with the committed partitions
insert into t_ddl select id, k from t_src where id > 40 and id <= 80;
commit;
select pn, count(*), min (k), max (k) from (
  select 'p0' pn, k from t_ddl partition (p0)
  union all select 'p1', k from t_ddl partition (p1)
  union all select 'p2', k from t_ddl partition (p2)
  union all select 'p4', k from t_ddl partition (p4)
  union all select 'p5', k from t_ddl partition (p5)
  union all select 'p6', k from t_ddl partition (p6)
  union all select 'p7', k from t_ddl partition (p7)
  union all select 'p8', k from t_ddl partition (p8)) x
group by pn order by pn;
-- the twin of the 80 rows of 7-2 and 7-3: the bounds after the drop, with no partition search
select pn, count(*), min (k), max (k) from (
  select case when k < 0 then 'p0' when k < 100 then 'p1' when k < 200 then 'p2' when k < 400 then 'p4'
              when k < 500 then 'p5' when k < 600 then 'p6' when k < 700 then 'p7' else 'p8' end pn, k
  from t_src where id <= 80) x
group by pn order by pn;

evaluate 'Case 8: list - ADD PARTITION then INSERT in the same transaction, then commit';
truncate table t_lst;
commit;
alter table t_lst add partition (partition pf values in (13, 14));
insert into t_lst select id, g + 2 from t_src where id <= 26;
select 'pa' pn, id, g from t_lst partition (pa)
union all select 'pb', id, g from t_lst partition (pb)
union all select 'pc', id, g from t_lst partition (pc)
union all select 'pd', id, g from t_lst partition (pd)
union all select 'pe', id, g from t_lst partition (pe)
union all select 'pf', id, g from t_lst partition (pf)
order by 1, 2;
commit;
autocommit on;

evaluate 'Case 9: range and list - UPDATE of the key moves rows to the partition of the new key';
truncate table t_rng;
insert into t_rng select id, k from t_src where id <= 30;
-- ids 28 to 30 (k 736 to 810) move from p8 to p0, ids 1 to 8 (k below 0) move up by 300, id 9 moves to p9
update t_rng set k = null where k >= 700;
update t_rng set k = k + 300 where k < 0;
update t_rng set k = 1000 where id = 9;
select 'p0' pn, id, k from t_rng partition (p0)
union all select 'p1', id, k from t_rng partition (p1)
union all select 'p2', id, k from t_rng partition (p2)
union all select 'p3', id, k from t_rng partition (p3)
union all select 'p4', id, k from t_rng partition (p4)
union all select 'p5', id, k from t_rng partition (p5)
union all select 'p6', id, k from t_rng partition (p6)
union all select 'p7', id, k from t_rng partition (p7)
union all select 'p8', id, k from t_rng partition (p8)
union all select 'p9', id, k from t_rng partition (p9)
order by 1, 2;
update t_lst set g = 0 where g = 14;
update t_lst set g = null where g = 13;
select 'pa' pn, id, g from t_lst partition (pa)
union all select 'pf', id, g from t_lst partition (pf)
order by 1, 2;

drop table t_src, t_rng, t_rng_nomax, t_lst, t_lst_nonull, t_lst_str, t_ddl;
