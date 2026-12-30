/**
 *  This test case verifies CBRD-29193: index skip scan chosen by cost without a hint, as the inner of a nested loop join, and turning to read the index in key order
 *
 *  With optimizer_auto_index_skip_scan on, an index skip scan is a plan the optimizer picks by cost without a hint,
 *  when the statistics are there and the groups of the skipped column are large. NO_INDEX_SS keeps it out, and the
 *  parameter is off by default. A nested loop join reads its inner with an index skip scan when the join term is on
 *  the second column. An index skip scan whose skipped column has many values turns to reading the rest of the index
 *  in key order. The traces show which scan each query took, and each query is followed by its NO_INDEX_SS twin.
 *
 *  Coverage:
 *    Case 1:  parameter on - a leading column of few values gets an index skip scan without a hint
 *    Case 2:  parameter on - a key list of 4 values gets an index skip scan, one of 20 values does not
 *    Case 3:  parameter on - a leading column of many values gets no index skip scan
 *    Case 4:  parameter on - NO_INDEX_SS keeps the index skip scan out
 *    Case 5:  parameter on - an index without statistics gets no index skip scan unless INDEX_SS asks for it
 *    Case 6:  parameter on - the inner of a nested loop join is an index skip scan, with a null outer value
 *    Case 7:  INDEX_SS on a leading column of many values turns to reading the index in key order
 *    Case 8:  INDEX_SS reads the inner of a nested loop join with an index skip scan
 *    Case 9:  parameter off - no index skip scan without a hint
 *    Case 10: parameter on - a range whose two bounds have different types gets an index skip scan without a hint
 *    Case 11: INDEX_SS on a hash partitioned table turns to reading the index in key order in each partition
 */
drop table if exists t_lo, t_hi, t_nost, t_out, t_part;

-- t_lo: 4 values of a, groups of 5000 keys, 78 leaf pages with the varchar key column s
create table t_lo (id int primary key, a int, b int, c int, s varchar(40));
insert into t_lo select rownum, mod(rownum, 4), mod(rownum, 1000), rownum, md5(rownum) from db_class x1, db_class x2, db_class x3 limit 20000;
create index i_lo_abs on t_lo (a, b, s);

-- t_hi: 10001 values of a, groups of 2 keys
create table t_hi (id int primary key, a int, b int, c int);
insert into t_hi select rownum, rownum div 2, mod(rownum, 1000), rownum from db_class x1, db_class x2, db_class x3 limit 20000;
create index i_hi_ab on t_hi (a, b);

-- t_nost: the index is created before the rows and no statistics are updated
create table t_nost (id int primary key, a int, b int, c int);
create index i_nost_ab on t_nost (a, b);
insert into t_nost select rownum, mod(rownum, 4), mod(rownum, 1000), rownum from db_class x1, db_class x2, db_class x3 limit 20000;

create table t_out (x int);
insert into t_out select rownum * 7 from db_class x1 limit 30;
insert into t_out values (null);

-- t_part: the rows of t_hi in 3 partitions, each with its own index tree of about 6000 values of a
create table t_part (id int primary key, a int, b int, c int) partition by hash (id) partitions 3;
insert into t_part select id, a, b, c from t_hi;
create index i_part_ab on t_part (a, b);

update statistics on t_lo, t_hi, t_out, t_part with fullscan;

set system parameters 'optimizer_auto_index_skip_scan=yes';
set trace on;

evaluate 'Case 1: parameter on - a leading column of few values gets an index skip scan without a hint';
select count(*), group_concat(id order by id) from t_lo where b = 7;
show trace;
select /*+ NO_INDEX_SS */ count(*), group_concat(id order by id) from t_lo where b = 7;
show trace;

evaluate 'Case 2: parameter on - a key list of 4 values gets an index skip scan, one of 20 values does not';
select count(*), sum(c), min(id), max(id) from t_lo where b in (1, 2, 3, 4);
show trace;
select /*+ NO_INDEX_SS */ count(*), sum(c), min(id), max(id) from t_lo where b in (1, 2, 3, 4);
show trace;
select count(*), sum(c), min(id), max(id) from t_lo where b in (1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20);
show trace;

evaluate 'Case 3: parameter on - a leading column of many values gets no index skip scan';
select count(*), group_concat(id order by id) from t_hi where b = 7;
show trace;

evaluate 'Case 4: parameter on - NO_INDEX_SS keeps the index skip scan out';
select /*+ NO_INDEX_SS */ count(*), group_concat(id order by id) from t_lo where b = 8;
show trace;

evaluate 'Case 5: parameter on - an index without statistics gets no index skip scan unless INDEX_SS asks for it';
select count(*), group_concat(id order by id) from t_nost where b = 7;
show trace;
select /*+ INDEX_SS */ count(*), group_concat(id order by id) from t_nost where b = 7;
show trace;

evaluate 'Case 6: parameter on - the inner of a nested loop join is an index skip scan, with a null outer value';
select count(*), sum(t_lo.c), min(t_lo.id), max(t_lo.id) from t_out, t_lo where t_lo.b = t_out.x;
show trace;
select /*+ NO_INDEX_SS */ count(*), sum(t_lo.c), min(t_lo.id), max(t_lo.id) from t_out, t_lo where t_lo.b = t_out.x;
show trace;

set system parameters 'optimizer_auto_index_skip_scan=default';

evaluate 'Case 7: INDEX_SS on a leading column of many values turns to reading the index in key order';
select /*+ INDEX_SS */ count(*), group_concat(id order by id) from t_hi where b = 7 using index i_hi_ab(+);
show trace;
select /*+ NO_INDEX_SS */ count(*), group_concat(id order by id) from t_hi where b = 7;

evaluate 'Case 8: INDEX_SS reads the inner of a nested loop join with an index skip scan';
select /*+ ORDERED USE_NL INDEX_SS */ count(*), sum(t_lo.c), min(t_lo.id), max(t_lo.id) from t_out, t_lo where t_lo.b = t_out.x;
show trace;

evaluate 'Case 9: parameter off - no index skip scan without a hint';
select count(*), group_concat(id order by id) from t_lo where b = 7;
show trace;

set system parameters 'optimizer_auto_index_skip_scan=yes';

evaluate 'Case 10: parameter on - a range whose two bounds have different types gets an index skip scan without a hint';
-- b is INT, the lower bound DOUBLE and the upper bound NUMERIC: the skip scan puts each value of a into both keys by itself
select count(*), group_concat(id order by id) from t_lo where b between 10.5e0 and 12.5;
show trace;
select /*+ NO_INDEX_SS */ count(*), group_concat(id order by id) from t_lo where b between 10.5e0 and 12.5;
show trace;
prepare q_skip from 'select count(*), sum(c), min(id), max(id) from t_lo where b between ? and ?';
execute q_skip using 10.5e0, 12.5;
show trace;
execute q_skip using '11', 13.5e0;
show trace;
deallocate prepare q_skip;
select /*+ NO_INDEX_SS */ count(*), sum(c), min(id), max(id) from t_lo where b between 11 and 13;

set system parameters 'optimizer_auto_index_skip_scan=default';

evaluate 'Case 11: INDEX_SS on a hash partitioned table turns to reading the index in key order in each partition';
select /*+ INDEX_SS */ count(*), group_concat(id order by id) from t_part where b = 7 using index i_part_ab(+);
show trace;
select /*+ NO_INDEX_SS */ count(*), group_concat(id order by id) from t_part where b = 7;

set trace off;
drop table t_lo, t_hi, t_nost, t_out, t_part;
