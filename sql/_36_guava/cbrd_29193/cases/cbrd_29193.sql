/**
 *  This test case verifies CBRD-29193: index skip scan chosen by cost without a hint, as the inner of a nested loop join, and turning to read the index in key order
 *
 *  An index skip scan is a plan the optimizer picks by cost without a hint, when the statistics are there and the
 *  groups of the skipped column are large. NO_INDEX_SS keeps it out, and so does optimizer_auto_index_skip_scan=no,
 *  which is yes by default. A nested loop join reads its inner with an index skip scan when the join term is on the
 *  second column. An index skip scan whose skipped column has many values turns to reading the rest of the index in
 *  key order. The traces show which scan each query took, and each query that takes an index skip scan has a
 *  NO_INDEX_SS twin with the same rows. Where a case checks the order of the rows, group_concat over a NO_MERGE
 *  derived table keeps the order they came in.
 *
 *  Coverage:
 *    Case 1:  a leading column of few values gets an index skip scan without a hint
 *    Case 2:  a key list of 4 values gets an index skip scan, one of 20 values does not
 *    Case 3:  a leading column of many values gets no index skip scan
 *    Case 4:  NO_INDEX_SS keeps the index skip scan out
 *    Case 5:  an index without statistics gets no index skip scan unless INDEX_SS asks for it
 *    Case 6:  the inner of a nested loop join is an index skip scan without a hint, with a null outer value
 *    Case 7:  INDEX_SS on a leading column of many values turns to reading the index in key order
 *    Case 8:  INDEX_SS reads the inner of a nested loop join with an index skip scan
 *    Case 9:  optimizer_auto_index_skip_scan=no - no index skip scan without a hint, and one again after the default is back
 *    Case 10: a range whose two bounds have different types gets an index skip scan without a hint
 *    Case 11: INDEX_SS on a hash partitioned table turns to reading the index in key order in each partition
 *    Case 12: an index skip scan without a hint skips GROUP BY, covering and not covering the aggregates
 *    Case 13: an index skip scan without a hint skips ORDER BY over two ranges and with a key filter, null leading values in both directions
 *    Case 14: an index of mixed directions gives the key list in the order of ORDER BY and GROUP BY for each leading value
 *    Case 15: of two indexes, the index skip scan takes the one that covers the query, or the one USING INDEX names
 */
drop table if exists t_lo, t_hi, t_nost, t_out, t_part, t_mix;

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

-- t_mix: 4 values of a and null, groups of 4000 keys, the first column of the index descending and the second ascending
create table t_mix (id int primary key, a int, b int, c int, s varchar(40));
insert into t_mix select rownum, nullif(mod(rownum, 5), 0), mod(rownum div 5, 1000), rownum, md5(rownum) from db_class x1, db_class x2, db_class x3 limit 20000;
create index i_mix_dbs on t_mix (a desc, b, s);

update statistics on t_lo, t_hi, t_out, t_part, t_mix with fullscan;

set trace on;

evaluate 'Case 1: a leading column of few values gets an index skip scan without a hint';
select count(*), group_concat(id order by id) from t_lo where b = 7;
show trace;
select /*+ NO_INDEX_SS */ count(*), group_concat(id order by id) from t_lo where b = 7;
show trace;

evaluate 'Case 2: a key list of 4 values gets an index skip scan, one of 20 values does not';
select count(*), sum(c), min(id), max(id) from t_lo where b in (1, 2, 3, 4);
show trace;
select /*+ NO_INDEX_SS */ count(*), sum(c), min(id), max(id) from t_lo where b in (1, 2, 3, 4);
show trace;
select count(*), sum(c), min(id), max(id) from t_lo where b in (1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20);
show trace;

evaluate 'Case 3: a leading column of many values gets no index skip scan';
select count(*), group_concat(id order by id) from t_hi where b = 7;
show trace;

evaluate 'Case 4: NO_INDEX_SS keeps the index skip scan out';
select /*+ NO_INDEX_SS */ count(*), group_concat(id order by id) from t_lo where b = 8;
show trace;

evaluate 'Case 5: an index without statistics gets no index skip scan unless INDEX_SS asks for it';
select count(*), group_concat(id order by id) from t_nost where b = 7;
show trace;
select /*+ INDEX_SS */ count(*), group_concat(id order by id) from t_nost where b = 7;
show trace;

evaluate 'Case 6: the inner of a nested loop join is an index skip scan without a hint, with a null outer value';
select count(*), sum(t_lo.c), min(t_lo.id), max(t_lo.id) from t_out, t_lo where t_lo.b = t_out.x;
show trace;
select /*+ NO_INDEX_SS */ count(*), sum(t_lo.c), min(t_lo.id), max(t_lo.id) from t_out, t_lo where t_lo.b = t_out.x;
show trace;

evaluate 'Case 7: INDEX_SS on a leading column of many values turns to reading the index in key order';
select /*+ INDEX_SS */ count(*), group_concat(id order by id) from t_hi where b = 7 using index i_hi_ab(+);
show trace;
select /*+ NO_INDEX_SS */ count(*), group_concat(id order by id) from t_hi where b = 7;

evaluate 'Case 8: INDEX_SS reads the inner of a nested loop join with an index skip scan';
select /*+ ORDERED USE_NL INDEX_SS */ count(*), sum(t_lo.c), min(t_lo.id), max(t_lo.id) from t_out, t_lo where t_lo.b = t_out.x;
show trace;

evaluate 'Case 9: optimizer_auto_index_skip_scan=no - no index skip scan without a hint, and one again after the default is back';
-- the query of Case 1, whose cached plan is an index skip scan
set system parameters 'optimizer_auto_index_skip_scan=no';
select count(*), group_concat(id order by id) from t_lo where b = 7;
show trace;
set system parameters 'optimizer_auto_index_skip_scan=default';
select count(*), group_concat(id order by id) from t_lo where b = 7;
show trace;

evaluate 'Case 10: a range whose two bounds have different types gets an index skip scan without a hint';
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

evaluate 'Case 11: INDEX_SS on a hash partitioned table turns to reading the index in key order in each partition';
select /*+ INDEX_SS */ count(*), group_concat(id order by id) from t_part where b = 7 using index i_part_ab(+);
show trace;
select /*+ NO_INDEX_SS */ count(*), group_concat(id order by id) from t_part where b = 7;

evaluate 'Case 12: an index skip scan without a hint skips GROUP BY, covering and not covering the aggregates';
select a, b, count(*), count(distinct s), min(s), max(s) from t_lo where b between 7 and 9 group by a, b;
show trace;
select /*+ NO_INDEX_SS */ a, b, count(*), count(distinct s), min(s), max(s) from t_lo where b between 7 and 9 group by a, b order by a, b;
select a, b, sum(c), sum(distinct c), avg(c), count(c), round(stddev_pop(c), 2), round(var_samp(c), 2) from t_lo where b between 7 and 9 group by a, b;
show trace;
select /*+ NO_INDEX_SS */ a, b, sum(c), sum(distinct c), avg(c), count(c), round(stddev_pop(c), 2), round(var_samp(c), 2) from t_lo where b between 7 and 9 group by a, b order by a, b;

evaluate 'Case 13: an index skip scan without a hint skips ORDER BY over two ranges and with a key filter, null leading values in both directions';
select group_concat(concat(a, ':', b, ':', k)) from (select /*+ NO_MERGE */ a, b, substr(s, 1, 4) k from t_lo where b between 5 and 6 or b between 445 and 446 order by a, b, s) x;
show trace;
select group_concat(concat(a, ':', b, ':', k)) from (select /*+ NO_MERGE NO_INDEX_SS */ a, b, substr(s, 1, 4) k from t_lo where b between 5 and 6 or b between 445 and 446 order by a, b, s) x;
select group_concat(concat(nvl(a, -1), ':', b, ':', id)) from (select /*+ NO_MERGE */ a, b, id from t_mix where b > 995 and s > '8' order by a desc, b, s) x;
show trace;
select group_concat(concat(nvl(a, -1), ':', b, ':', id)) from (select /*+ NO_MERGE NO_INDEX_SS */ a, b, id from t_mix where b > 995 and s > '8' order by a desc, b, s) x;
select group_concat(concat(nvl(a, -1), ':', b, ':', id)) from (select /*+ NO_MERGE */ a, b, id from t_mix where b > 995 and s > '8' order by a, b desc, s desc) x;
show trace;
select group_concat(concat(nvl(a, -1), ':', b, ':', id)) from (select /*+ NO_MERGE NO_INDEX_SS */ a, b, id from t_mix where b > 995 and s > '8' order by a, b desc, s desc) x;

evaluate 'Case 14: an index of mixed directions gives the key list in the order of ORDER BY and GROUP BY for each leading value';
select group_concat(concat(nvl(a, -1), ':', b, ':', k)) from (select /*+ NO_MERGE */ a, b, substr(s, 1, 4) k from t_mix where b in (7, 97) order by a desc, b, s) x;
show trace;
select group_concat(concat(nvl(a, -1), ':', b, ':', k)) from (select /*+ NO_MERGE NO_INDEX_SS */ a, b, substr(s, 1, 4) k from t_mix where b in (7, 97) order by a desc, b, s) x;
select group_concat(concat(nvl(a, -1), ':', b, ':', k)) from (select /*+ NO_MERGE */ a, b, substr(s, 1, 4) k from t_mix where b in (7, 97) order by a, b desc, s desc) x;
show trace;
select group_concat(concat(nvl(a, -1), ':', b, ':', k)) from (select /*+ NO_MERGE NO_INDEX_SS */ a, b, substr(s, 1, 4) k from t_mix where b in (7, 97) order by a, b desc, s desc) x;
select group_concat(concat(nvl(a, -1), ':', b, ':', n)) from (select /*+ NO_MERGE */ a, b, count(*) n from t_mix where b in (7, 97) group by a desc, b) x;
show trace;
select group_concat(concat(nvl(a, -1), ':', b, ':', n)) from (select /*+ NO_MERGE NO_INDEX_SS */ a, b, count(*) n from t_mix where b in (7, 97) group by a desc, b order by a desc, b) x;

evaluate 'Case 15: of two indexes, the index skip scan takes the one that covers the query, or the one USING INDEX names';
create index i_mix_bare on t_mix (a, b);
update statistics on t_mix with fullscan;
select count(*), min(s), max(s) from t_mix where b between 105 and 106 or b between 445 and 446;
show trace;
select /*+ NO_INDEX_SS */ count(*), min(s), max(s) from t_mix where b between 105 and 106 or b between 445 and 446;
select count(*), min(s), max(s) from t_mix where b between 105 and 106 using index i_mix_bare;
show trace;
select /*+ NO_INDEX_SS */ count(*), min(s), max(s) from t_mix where b between 105 and 106;

set trace off;
drop table t_lo, t_hi, t_nost, t_out, t_part, t_mix;
