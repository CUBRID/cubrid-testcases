/**
 *  This test case verifies CBRD-29302: Apply hash join runtime filters to expression join keys
 *
 *  A probe key that is an expression over the columns of one scan now gets a runtime filter on that scan, as a
 *  column key does. The rows that have no partner are dropped by the scan and no longer reach the probe. Integer
 *  additions, subtractions, multiplications, and MOD are computed for a batch of rows, other expressions row by row.
 *  A row whose expression fails passes the filter, so that only the join decides whether the statement fails.
 *  The filters of column keys are tested before the ones of expression keys.
 *
 *  Each case is judged by its result, which must equal the result of the same join run as a nested loop join. The
 *  cases that print a trace are also judged by its RUNTIME FILTER lines. CTP masks the digits of a trace, so only its
 *  words are compared.
 *
 *  Coverage:
 *    Case 1:  MOD over an INT product with NULL operands gets a filter, serial and parallel - result = nested loop join
 *    Case 2:  a CAST of the same key, evaluated row by row, gets a filter - result = nested loop join
 *    Case 3:  half of the rows join - the filter of the integer key stays, that of the CAST is taken off
 *    Case 4:  a zero divisor, a minimum value with the divisor -1, SMALLINT and BIGINT operands
 *    Case 5:  string keys with trailing spaces and with a case-insensitive collation
 *    Case 6:  a key column of the outer scan together with an expression key of the inner scan
 *    Case 7:  a row whose key overflows is dropped by an earlier join - no error, as in the nested loop join
 *    Case 8:  a row whose key overflows reaches the hash join - the error of the nested loop join
 *    Case 9:  host variables in the key, with the plan reused for a second set of values
 *    Case 10: an EXISTS subquery joined on an expression gets a filter
 *    Case 11: no filter for a join that also has a key column of an outer table, and for a LEFT OUTER JOIN
 *    Case 12: several joins on one scan - two expression keys, an expression key joined before a column key, the same
 *             with a DATETIME column key, and eight expression keys joined before a column key, which keeps its filter
 *    Case 13: the key reads a long VARCHAR that is stored compressed - the WHERE clause stays in the batch
 *    Case 14: the build input does not fit in max_hash_list_scan_size and spills
 *    Case 15: an index join that has no filter comes first - the filter of the CAST is taken off, that of the integer
 *             key stays
 *    Case 16: the key overflows only in rows whose WHERE clause is UNKNOWN - the scan keeps reading in batches
 *    Case 17: a hash join whose key finds a partner for every row comes first and drops rows by another condition - the
 *             filter of the CAST is taken off, that of the integer key stays
 *    Case 18: an integer key overflows after its filter has been judged and kept, behind an index join that has no
 *             filter - the filter, evaluated row by row from there on, is taken off
 *    Case 19: a correlated subquery in the WHERE clause of the scan drops rows after the filters - the filter of the
 *             CAST is taken off
 *    Case 20: two CAST keys, the filter of the first drops one row of five and is taken off - that of the second,
 *             which drops nine rows of ten, is taken off as well
 *    Case 21: an integer key overflows after the filter of the second key, a CAST, has been kept. Its own filter, which
 *             drops half of the rows, is taken off - the kept one is taken off as well
 *    Case 22: the batch cannot read the first key, a CAST of a DATETIME to DATE, whose filter drops most of the rows and
 *             stays - the second key, a CAST, is computed only for the rows that filter leaves
 *    Case 23: the same with a first key that the batch gives up at the first row, a substring of a compressed VARCHAR
 *    Case 24: a scan of 3,000 rows, the filter of a CAST drops half of them - it is judged that early and taken off
 *    Case 25: the filter of a CAST drops each of the first 1,000 rows and none of the 2,000 after them - it is judged
 *             again and taken off
 *    Case 26: two CAST keys, the filter of the first drops none of the first 500 rows and each of the others - that of
 *             the second is on behind it, so it is judged only after 4,096 rows and stays
 *    Case 27: a scan of 3,000 rows, two CAST keys whose filters drop a half and a third - that of the second is taken
 *             off, then that of the first, which has no filter on behind it any more
 *    Case 28: a scan of 3,000 rows, a CAST key and an integer key behind it, whose filters drop half of the rows - that
 *             of the CAST is taken off, that of the integer key does not delay it and stays
 *    Case 29: a key that writes and reads a CFILE gets no filter
 */

drop table if exists t_build, t_probe, t_group, t_limit, t_limit_build, t_string, t_string_build, t_wide, t_wide_build, t_unknown, t_period, t_long, t_day, t_few;

-- 100 build rows, ka holds 1..100
create table t_build (ka int, ka_bigint bigint, group_id int, v int, stamp datetime);
insert into t_build select rownum, rownum, mod(rownum, 5), rownum, adddate(datetime'2026-01-01 00:00:00', rownum) from db_class a, db_class b limit 100;

-- 6,000 probe rows on 105 heap pages. The rows are more than the 4,096 after which a filter that drops too little is taken
-- off (the last filter, if its key is evaluated row by row: 256, and again whenever they double), the pages more than the
-- parallel_scan_page_threshold that test_mode=yes lowers from 256 to 32, so that the PARALLEL(4) queries scan them in
-- parallel workers.
-- mod(ca * cb, 1000) finds a partner in one row of ten, mod(ca * cb, 200) in one row of two. Every eleventh cb is NULL
create table t_probe (id int primary key, ca int, cb int, group_id int, v int, stamp datetime, pad varchar(200));
insert into t_probe
  select rownum, rownum, case when mod(rownum, 11) = 0 then null else 7 end, mod(rownum, 5), rownum,
    adddate(datetime'2026-01-01 00:00:00', rownum), repeat('p', 200)
  from db_class a, db_class b, db_class c limit 6000;

create table t_group (group_id int primary key, v int);
insert into t_group select rownum - 1, rownum * 10 from db_class limit 5;

update statistics on t_build, t_probe, t_group with fullscan;


evaluate 'Case 1: MOD over an INT product with NULL operands gets a filter; result = nested loop join';
set trace on;
select /*+ recompile ORDERED USE_HASH(b) PARALLEL(0) */ count(*), sum(p.v), sum(b.v) from t_probe p, t_build b where mod(p.ca * p.cb, 1000) = b.ka;
show trace;
set trace off;
select /*+ ORDERED USE_HASH(b) PARALLEL(4) */ count(*), sum(p.v), sum(b.v) from t_probe p, t_build b where mod(p.ca * p.cb, 1000) = b.ka;
select /*+ ORDERED USE_NL(b) */ count(*), sum(p.v), sum(b.v) from t_probe p, t_build b where mod(p.ca * p.cb, 1000) = b.ka;


evaluate 'Case 2: a CAST of the same key, evaluated row by row, gets a filter; result = nested loop join';
set trace on;
select /*+ recompile ORDERED USE_HASH(b) PARALLEL(0) */ count(*), sum(p.v), sum(b.v) from t_probe p, t_build b where cast(mod(p.ca * p.cb, 1000) as bigint) = b.ka_bigint;
show trace;
set trace off;
select /*+ ORDERED USE_HASH(b) PARALLEL(4) */ count(*), sum(p.v), sum(b.v) from t_probe p, t_build b where cast(mod(p.ca * p.cb, 1000) as bigint) = b.ka_bigint;
select /*+ ORDERED USE_NL(b) */ count(*), sum(p.v), sum(b.v) from t_probe p, t_build b where cast(mod(p.ca * p.cb, 1000) as bigint) = b.ka_bigint;


evaluate 'Case 3: half of the rows join, the filter of the integer key stays and that of the CAST is taken off; result = nested loop join';
set trace on;
select /*+ recompile ORDERED USE_HASH(b) PARALLEL(0) */ count(*), sum(p.v), sum(b.v) from t_probe p, t_build b where mod(p.ca * p.cb, 200) = b.ka;
show trace;
select /*+ recompile ORDERED USE_HASH(b) PARALLEL(0) */ count(*), sum(p.v), sum(b.v) from t_probe p, t_build b where cast(mod(p.ca * p.cb, 200) as bigint) = b.ka_bigint;
show trace;
set trace off;
select /*+ ORDERED USE_NL(b) */ count(*), sum(p.v), sum(b.v) from t_probe p, t_build b where mod(p.ca * p.cb, 200) = b.ka;


evaluate 'Case 4: a zero divisor, a minimum value with the divisor -1, SMALLINT and BIGINT operands; result = nested loop join';
create table t_limit (id int, ca int, cb int, sa smallint, sb smallint, la bigint, lb bigint);
insert into t_limit values (1, 5, 0, 5, 0, 5, 0);
insert into t_limit values (2, -2147483648, -1, -32768, -1, -9223372036854775808, -1);
insert into t_limit values (3, -7, 3, -7, 3, -7, 3);
insert into t_limit values (4, 7, -3, 7, -3, 7, -3);
insert into t_limit values (5, null, 3, null, 3, null, 3);
insert into t_limit values (6, 7, null, 7, null, 7, null);
insert into t_limit values (7, 100, 99, 100, 99, 100, 99);
insert into t_limit values (8, 100, 33, 100, 33, 100, 33);
insert into t_limit values (9, 77, 50, 77, 50, 77, 50);
create table t_limit_build (k int);
insert into t_limit_build values (5), (0), (-1), (1);
set trace on;
select /*+ recompile ORDERED USE_HASH(b) PARALLEL(0) */ t.id, b.k from t_limit t, t_limit_build b where mod(t.ca, t.cb) = b.k order by t.id;
show trace;
set trace off;
select /*+ ORDERED USE_NL(b) */ t.id, b.k from t_limit t, t_limit_build b where mod(t.ca, t.cb) = b.k order by t.id;
select /*+ ORDERED USE_HASH(b) */ t.id, b.k from t_limit t, t_limit_build b where mod(t.sa, t.sb) = b.k order by t.id;
select /*+ ORDERED USE_NL(b) */ t.id, b.k from t_limit t, t_limit_build b where mod(t.sa, t.sb) = b.k order by t.id;
select /*+ ORDERED USE_HASH(b) */ t.id, b.k from t_limit t, t_limit_build b where mod(t.la, t.lb) = b.k order by t.id;
select /*+ ORDERED USE_NL(b) */ t.id, b.k from t_limit t, t_limit_build b where mod(t.la, t.lb) = b.k order by t.id;


evaluate 'Case 5: string keys with trailing spaces and with a case-insensitive collation; result = nested loop join';
create table t_string (id int, sa varchar(10), sb char(5), si varchar(10) collate utf8_en_ci);
insert into t_string values (1, 'a', 'x', 'a'), (2, 'A', 'x', 'A'), (3, 'b', 'y ', 'b'), (4, null, 'x', null), (5, 'zz', 'zz', 'zz');
create table t_string_build (k varchar(20), ki varchar(20) collate utf8_en_ci);
-- sb is char(5), so concat () keeps the spaces that pad it, and k holds one value with them and one without
insert into t_string_build values ('a-x    ', 'A-'), ('b-y', 'B-');
set trace on;
select /*+ recompile ORDERED USE_HASH(b) PARALLEL(0) */ t.id, t.sa, b.k from t_string t, t_string_build b where concat(t.sa, '-', t.sb) = b.k order by t.id;
show trace;
set trace off;
select /*+ ORDERED USE_NL(b) */ t.id, t.sa, b.k from t_string t, t_string_build b where concat(t.sa, '-', t.sb) = b.k order by t.id;
select /*+ ORDERED USE_HASH(b) */ t.id, t.si, b.ki from t_string t, t_string_build b where concat(t.si, '-') = b.ki order by t.id;
select /*+ ORDERED USE_NL(b) */ t.id, t.si, b.ki from t_string t, t_string_build b where concat(t.si, '-') = b.ki order by t.id;


evaluate 'Case 6: a key column of the outer scan together with an expression key of the inner scan; result = nested loop join';
set trace on;
select /*+ recompile ORDERED USE_NL(p) USE_HASH(b) PARALLEL(0) */ count(*), sum(p.v), sum(b.v) from t_group g, t_probe p, t_build b where p.group_id = g.group_id and mod(p.ca * p.cb, 1000) = b.ka and g.group_id = b.group_id;
show trace;
set trace off;
select /*+ ORDERED USE_NL(p, b) */ count(*), sum(p.v), sum(b.v) from t_group g, t_probe p, t_build b where p.group_id = g.group_id and mod(p.ca * p.cb, 1000) = b.ka and g.group_id = b.group_id;


-- the group 99 of the overflowing row is not in t_group. Case 8 reads the same row
evaluate 'Case 7: a row whose key overflows is dropped by an earlier join; result = nested loop join, no error';
insert into t_probe values (6001, 2147483647, 2, 99, 0, null, null);
set trace on;
select /*+ recompile ORDERED USE_NL(g) USE_HASH(b) PARALLEL(0) */ count(*), sum(p.v), sum(b.v) from t_probe p, t_group g, t_build b where g.group_id = p.group_id and mod(p.ca * p.cb, 1000) = b.ka;
show trace;
set trace off;
select /*+ ORDERED USE_NL(g, b) */ count(*), sum(p.v), sum(b.v) from t_probe p, t_group g, t_build b where g.group_id = p.group_id and mod(p.ca * p.cb, 1000) = b.ka;
-- the filter of the CAST is taken off behind the index join (Case 15), so the first row overflows for it
update t_probe set ca = 2147483647, cb = 2, group_id = 99 where id = 1;
set trace on;
select /*+ recompile ORDERED USE_NL(g) USE_HASH(b) PARALLEL(0) */ count(*), sum(p.v), sum(b.v) from t_probe p, t_group g, t_build b where g.group_id = p.group_id and cast(mod(p.ca * p.cb, 1000) as bigint) = b.ka_bigint;
show trace;
set trace off;
select /*+ ORDERED USE_NL(g, b) */ count(*), sum(p.v), sum(b.v) from t_probe p, t_group g, t_build b where g.group_id = p.group_id and cast(mod(p.ca * p.cb, 1000) as bigint) = b.ka_bigint;
update t_probe set ca = 1, cb = 7, group_id = 1 where id = 1;


evaluate 'Case 8: a row whose key overflows reaches the hash join; both joins fail with the same error';
select /*+ ORDERED USE_HASH(b) */ count(*) from t_probe p, t_build b where mod(p.ca * p.cb, 1000) = b.ka;
select /*+ ORDERED USE_NL(b) */ count(*) from t_probe p, t_build b where mod(p.ca * p.cb, 1000) = b.ka;
delete from t_probe where id = 6001;


evaluate 'Case 9: host variables in the key, with the plan reused for a second set of values; result = nested loop join';
prepare q_hash from 'select /*+ ORDERED USE_HASH(b) PARALLEL(0) */ count(*), sum(p.v), sum(b.v) from t_probe p, t_build b where mod(p.ca * ?, ?) = b.ka';
set trace on;
execute q_hash using 7, 1000;
show trace;
execute q_hash using 11, 1700;
show trace;
set trace off;
deallocate prepare q_hash;
prepare q_nl from 'select /*+ ORDERED USE_NL(b) */ count(*), sum(p.v), sum(b.v) from t_probe p, t_build b where mod(p.ca * ?, ?) = b.ka';
execute q_nl using 7, 1000;
execute q_nl using 11, 1700;
deallocate prepare q_nl;


evaluate 'Case 10: an EXISTS subquery joined on an expression gets a filter; result = the same join on the distinct build keys';
set trace on;
select /*+ recompile PARALLEL(0) */ count(*), sum(p.v) from t_probe p where exists (select /*+ USE_HASH */ 1 from t_build b where b.ka = mod(p.ca * p.cb, 1000));
show trace;
set trace off;
select /*+ ORDERED USE_NL(b) */ count(*), sum(p.v) from t_probe p, t_build b where b.ka = mod(p.ca * p.cb, 1000);


evaluate 'Case 11: no filter for a join that also has a key column of an outer table, and for a LEFT OUTER JOIN; result = nested loop join';
set trace on;
select /*+ recompile ORDERED USE_NL(g) USE_HASH(b) PARALLEL(0) */ count(*), sum(p.v), sum(b.v) from t_probe p, t_group g, t_build b where p.group_id = g.group_id and g.group_id + 0 = b.group_id and mod(p.ca * p.cb, 1000) = b.ka;
show trace;
select /*+ recompile ORDERED USE_HASH(b) PARALLEL(0) */ count(*), sum(p.v), sum(b.v) from t_probe p left outer join t_build b on mod(p.ca * p.cb, 1000) = b.ka;
show trace;
set trace off;
select /*+ ORDERED USE_NL(g, b) */ count(*), sum(p.v), sum(b.v) from t_probe p, t_group g, t_build b where p.group_id = g.group_id and g.group_id + 0 = b.group_id and mod(p.ca * p.cb, 1000) = b.ka;
select /*+ ORDERED USE_NL(b) */ count(*), sum(p.v), sum(b.v) from t_probe p left outer join t_build b on mod(p.ca * p.cb, 1000) = b.ka;


evaluate 'Case 12: several joins on one scan, the filter of a column key is tested first and is kept; result = nested loop join';
set trace on;
select /*+ recompile ORDERED USE_HASH(b, c) PARALLEL(0) */ count(*), sum(p.v), sum(b.v), sum(c.v) from t_probe p, t_build b, t_build c where mod(p.ca * p.cb, 1000) = b.ka and cast(mod(p.ca * 3, 1000) as bigint) = c.ka_bigint;
show trace;
-- half of the rows find a partner in b, so its filter would be taken off if it saw all of them. The filter of c leaves
-- it 100 rows, too few to judge it
select /*+ recompile ORDERED USE_HASH(b, c) PARALLEL(0) */ count(*), sum(p.v), sum(b.v), sum(c.v) from t_probe p, t_build b, t_build c where cast(mod(p.ca * p.cb, 200) as bigint) = b.ka_bigint and p.id = c.ka;
show trace;
-- the batch does not read a DATETIME key, so the filter of c runs row by row. The filter of the expression must wait
-- behind it: it drops one row of twenty and would be taken off if it saw all of them
select /*+ recompile ORDERED USE_HASH(b, c) PARALLEL(0) */ count(*), sum(p.v), sum(b.v), sum(c.v) from t_probe p, t_build b, t_build c where abs(mod(p.ca * 7, 105)) = b.ka and p.stamp = c.stamp;
show trace;
-- a scan has at most eight filters: the last expression key goes without one, not the column key of k
select /*+ recompile ORDERED USE_HASH(b, c, d, e, f, g, h, i, k) PARALLEL(0) */ count(*), sum(p.v), sum(k.v)
  from t_probe p, t_build b, t_build c, t_build d, t_build e, t_build f, t_build g, t_build h, t_build i, t_build k
  where mod(p.ca * 7, 200) = b.ka and mod(p.ca * 7, 200) = c.ka and mod(p.ca * 7, 200) = d.ka and mod(p.ca * 7, 200) = e.ka
    and mod(p.ca * 7, 200) = f.ka and mod(p.ca * 7, 200) = g.ka and mod(p.ca * 7, 200) = h.ka and mod(p.ca * 7, 200) = i.ka
    and p.id = k.ka;
show trace;
set trace off;
select /*+ ORDERED USE_NL(b, c) */ count(*), sum(p.v), sum(b.v), sum(c.v) from t_probe p, t_build b, t_build c where mod(p.ca * p.cb, 1000) = b.ka and cast(mod(p.ca * 3, 1000) as bigint) = c.ka_bigint;
select /*+ ORDERED USE_NL(b, c) */ count(*), sum(p.v), sum(b.v), sum(c.v) from t_probe p, t_build b, t_build c where cast(mod(p.ca * p.cb, 200) as bigint) = b.ka_bigint and p.id = c.ka;
select /*+ ORDERED USE_NL(b, c) */ count(*), sum(p.v), sum(b.v), sum(c.v) from t_probe p, t_build b, t_build c where abs(mod(p.ca * 7, 105)) = b.ka and p.stamp = c.stamp;
-- ka is unique in t_build, so the eight equal keys are one join
select /*+ ORDERED USE_NL(b, k) */ count(*), sum(p.v), sum(k.v) from t_probe p, t_build b, t_build k where mod(p.ca * 7, 200) = b.ka and p.id = k.ka;


evaluate 'Case 13: the key reads a long VARCHAR that is stored compressed, the WHERE clause stays in the batch; result = nested loop join';
-- 6,000 rows on 33 heap pages. s holds 1,210 bytes, over the 255 bytes from which a VARCHAR is stored compressed, and a
-- column declared this wide does not fit in the buffer into which the batch decompresses values
create table t_wide (id int, ca int, s varchar(4000));
insert into t_wide select id, mod(id, 100), lpad(id, 10, '0') || repeat('abcdefgh', 150) from t_probe;
create table t_wide_build (k varchar(10));
insert into t_wide_build select lpad(ka * 50, 10, '0') from t_build where ka <= 40;
update statistics on t_wide, t_wide_build with fullscan;
set trace on;
select /*+ recompile ORDERED USE_HASH(b) PARALLEL(0) */ count(*), sum(t.id) from t_wide t, t_wide_build b where t.ca < 60 and substr(t.s, 1, 10) = b.k;
show trace;
set trace off;
select /*+ ORDERED USE_HASH(b) PARALLEL(4) */ count(*), sum(t.id) from t_wide t, t_wide_build b where t.ca < 60 and substr(t.s, 1, 10) = b.k;
select /*+ ORDERED USE_NL(b) */ count(*), sum(t.id) from t_wide t, t_wide_build b where t.ca < 60 and substr(t.s, 1, 10) = b.k;


evaluate 'Case 14: the build input spills; result = the rows whose key is in the range of the build ids';
set system parameters 'max_hash_list_scan_size=32K';
set trace on;
select /*+ recompile ORDERED USE_HASH(b) PARALLEL(0) */ count(*), sum(p.v), sum(b.v) from t_probe p, t_probe b where p.ca * 3 = b.id;
show trace;
set trace off;
set system parameters 'max_hash_list_scan_size=default';
select count(*), sum(v), sum(ca * 3) from t_probe where ca * 3 <= 6000;


evaluate 'Case 15: an index join that has no filter comes first, the filter of the CAST is taken off and that of the integer key stays; result = nested loop join';
-- both filters drop nine rows of ten. The index join may drop rows before the CAST is evaluated for them
set trace on;
select /*+ recompile ORDERED USE_NL(g) USE_HASH(b) PARALLEL(0) */ count(*), sum(p.v), sum(b.v) from t_probe p, t_group g, t_build b where g.group_id = p.group_id and g.v < 20 and cast(mod(p.ca * p.cb, 1000) as bigint) = b.ka_bigint;
show trace;
select /*+ recompile ORDERED USE_NL(g) USE_HASH(b) PARALLEL(0) */ count(*), sum(p.v), sum(b.v) from t_probe p, t_group g, t_build b where g.group_id = p.group_id and g.v < 20 and mod(p.ca * p.cb, 1000) = b.ka;
show trace;
set trace off;
select /*+ ORDERED USE_NL(g, b) */ count(*), sum(p.v), sum(b.v) from t_probe p, t_group g, t_build b where g.group_id = p.group_id and g.v < 20 and mod(p.ca * p.cb, 1000) = b.ka;


evaluate 'Case 16: the key overflows only in rows whose WHERE clause is UNKNOWN, the scan keeps reading in batches; result = nested loop join';
-- one row of fifty, so that every heap page has one
create table t_unknown (id int, ca int, flag int, pad varchar(200));
insert into t_unknown
  select id, case when mod(id, 50) = 0 then 2147483647 else id end, case when mod(id, 50) = 0 then null else 1 end, pad from t_probe;
update statistics on t_unknown with fullscan;
set trace on;
select /*+ recompile ORDERED USE_HASH(b) PARALLEL(0) */ count(*), sum(t.id), sum(b.v) from t_unknown t, t_build b where t.flag < 5 and t.ca * 7 = b.ka;
show trace;
set trace off;
select /*+ ORDERED USE_HASH(b) PARALLEL(4) */ count(*), sum(t.id), sum(b.v) from t_unknown t, t_build b where t.flag < 5 and t.ca * 7 = b.ka;
select /*+ ORDERED USE_NL(b) */ count(*), sum(t.id), sum(b.v) from t_unknown t, t_build b where t.flag < 5 and t.ca * 7 = b.ka;


evaluate 'Case 17: a hash join drops rows by a condition besides its key, the filter of the CAST behind it is taken off and that of the integer key stays; result = nested loop join';
-- every group has one row, valid for a tenth of the ids. The filter on group_id drops nothing
create table t_period (group_id int, from_id int, to_id int);
insert into t_period select group_id, 1, 600 from t_group;
update statistics on t_period with fullscan;
set trace on;
select /*+ recompile ORDERED USE_HASH(g, b) PARALLEL(0) */ count(*), sum(p.v), sum(b.v) from t_probe p, t_period g, t_build b where g.group_id = p.group_id and p.id between g.from_id and g.to_id and cast(mod(p.ca * p.cb, 1000) as bigint) = b.ka_bigint;
show trace;
select /*+ recompile ORDERED USE_HASH(g, b) PARALLEL(0) */ count(*), sum(p.v), sum(b.v) from t_probe p, t_period g, t_build b where g.group_id = p.group_id and p.id between g.from_id and g.to_id and mod(p.ca * p.cb, 1000) = b.ka;
show trace;
set trace off;
select /*+ ORDERED USE_NL(g, b) */ count(*), sum(p.v), sum(b.v) from t_probe p, t_period g, t_build b where g.group_id = p.group_id and p.id between g.from_id and g.to_id and mod(p.ca * p.cb, 1000) = b.ka;


evaluate 'Case 18: an integer key leaves the batch after its filter has been kept, behind an index join, the filter is taken off; result = nested loop join';
update t_unknown set ca = id where id <= 5000;
set trace on;
select /*+ recompile ORDERED USE_NL(g) USE_HASH(b) PARALLEL(0) */ count(*), sum(t.id), sum(b.v) from t_unknown t, t_group g, t_build b where g.group_id = t.flag and t.flag < 5 and t.ca * 7 = b.ka;
show trace;
set trace off;
select /*+ ORDERED USE_NL(g, b) */ count(*), sum(t.id), sum(b.v) from t_unknown t, t_group g, t_build b where g.group_id = t.flag and t.flag < 5 and t.ca * 7 = b.ka;


evaluate 'Case 19: a correlated subquery of the scan drops rows, the filter of the CAST is taken off; result = nested loop join';
set trace on;
select /*+ recompile ORDERED USE_HASH(b) PARALLEL(0) */ count(*), sum(p.v), sum(b.v) from t_probe p, t_build b where (select g.v from t_group g where g.group_id = p.group_id) < 20 and cast(mod(p.ca * p.cb, 1000) as bigint) = b.ka_bigint;
show trace;
set trace off;
select /*+ ORDERED USE_NL(b) */ count(*), sum(p.v), sum(b.v) from t_probe p, t_build b where (select g.v from t_group g where g.group_id = p.group_id) < 20 and cast(mod(p.ca * p.cb, 1000) as bigint) = b.ka_bigint;


evaluate 'Case 20: the filter of the first CAST drops one row of five and is taken off, that of the second CAST is taken off as well; result = nested loop join';
-- the second filter has been judged and kept by then, and is judged again when its rows have doubled
set trace on;
select /*+ recompile ORDERED USE_HASH(b, c) PARALLEL(0) */ count(*), sum(p.v), sum(b.v), sum(c.v) from t_probe p, t_build b, t_build c where cast(mod(p.ca, 125) as bigint) = b.ka_bigint and cast(mod(p.ca * 3, 1000) as bigint) = c.ka_bigint;
show trace;
set trace off;
select /*+ ORDERED USE_NL(b, c) */ count(*), sum(p.v), sum(b.v), sum(c.v) from t_probe p, t_build b, t_build c where cast(mod(p.ca, 125) as bigint) = b.ka_bigint and cast(mod(p.ca * 3, 1000) as bigint) = c.ka_bigint;


evaluate 'Case 21: an integer key leaves the batch and its filter is taken off after that of the second key has been kept, the kept one is taken off as well; result = nested loop join';
-- 24,000 rows in the order of p.id. The key of the first filter overflows in one row, whose WHERE clause is UNKNOWN, behind
-- 21,900 others. The second filter has then tested the half that the first one leaves, more than the 256 rows after
-- which it is judged
create table t_long (id int, n int, flag int, stamp datetime);
insert into t_long
  select x.id, case when x.id = 23500 then 2000000000 else x.id end, case when x.id = 23500 then null else 1 end, adddate(datetime'2026-01-01 00:00:00', mod(x.id, 100))
  from (select (n.group_id * 6000) + p.id as id from t_probe p, t_group n where n.group_id < 4) x;
update statistics on t_long with fullscan;
set trace on;
select /*+ recompile ORDERED USE_HASH(b, c) PARALLEL(0) */ count(*), sum(t.id), sum(b.v), sum(c.v) from t_long t, t_build b, t_build c where t.flag < 5 and mod(t.n * 7, 200) = b.ka and cast(mod(t.id * 201, 500) as bigint) = c.ka_bigint;
show trace;
set trace off;
select /*+ ORDERED USE_HASH(b, c) PARALLEL(4) */ count(*), sum(t.id), sum(b.v), sum(c.v) from t_long t, t_build b, t_build c where t.flag < 5 and mod(t.n * 7, 200) = b.ka and cast(mod(t.id * 201, 500) as bigint) = c.ka_bigint;
select /*+ ORDERED USE_NL(b, c) */ count(*), sum(t.id), sum(b.v), sum(c.v) from t_long t, t_build b, t_build c where t.flag < 5 and mod(t.n * 7, 200) = b.ka and cast(mod(t.id * 201, 500) as bigint) = c.ka_bigint;


evaluate 'Case 22: the first key, a CAST of a DATETIME, is tested outside the batch and its filter stays, the second key is computed only for the rows it leaves; result = nested loop join';
-- the second filter drops half of its rows, too few to stay. The first one leaves it 240 rows, less than the 256 after
-- which it is judged, so that it is taken off only if it tests rows that the first one drops
create table t_day (d date);
insert into t_day values (date'2026-01-02');
update statistics on t_day with fullscan;
set trace on;
select /*+ recompile ORDERED USE_HASH(d, b) PARALLEL(0) */ count(*), sum(t.id), sum(b.v) from t_long t, t_day d, t_build b where cast(t.stamp as date) = d.d and cast(mod(t.id * 201, 200) as bigint) = b.ka_bigint;
show trace;
set trace off;
select /*+ ORDERED USE_HASH(d, b) PARALLEL(4) */ count(*), sum(t.id), sum(b.v) from t_long t, t_day d, t_build b where cast(t.stamp as date) = d.d and cast(mod(t.id * 201, 200) as bigint) = b.ka_bigint;
select /*+ ORDERED USE_NL(d, b) */ count(*), sum(t.id), sum(b.v) from t_long t, t_day d, t_build b where cast(t.stamp as date) = d.d and cast(mod(t.id * 201, 200) as bigint) = b.ka_bigint;


evaluate 'Case 23: the first key, a substring of a compressed VARCHAR, leaves the batch at its first row and its filter stays, the second key is computed only for the rows it leaves; result = nested loop join';
-- the first filter leaves 1 % of 6,000 rows, the second one drops half of its rows, as in Case 22
set trace on;
select /*+ recompile ORDERED USE_HASH(w, b) PARALLEL(0) */ count(*), sum(t.id), sum(b.v) from t_wide t, t_wide_build w, t_build b where substr(t.s, 1, 10) = w.k and cast(mod(t.id, 200) as bigint) = b.ka_bigint;
show trace;
set trace off;
select /*+ ORDERED USE_HASH(w, b) PARALLEL(4) */ count(*), sum(t.id), sum(b.v) from t_wide t, t_wide_build w, t_build b where substr(t.s, 1, 10) = w.k and cast(mod(t.id, 200) as bigint) = b.ka_bigint;
select /*+ ORDERED USE_NL(w, b) */ count(*), sum(t.id), sum(b.v) from t_wide t, t_wide_build w, t_build b where substr(t.s, 1, 10) = w.k and cast(mod(t.id, 200) as bigint) = b.ka_bigint;


evaluate 'Case 24: a scan of 3,000 rows, the filter of the CAST drops half of them and is taken off; result = nested loop join';
-- n finds a partner in none of the first 1,000 rows and in every row after them
create table t_few (id int, n int);
insert into t_few select id, case when id <= 1000 then 1000 else mod(id, 100) + 1 end from t_probe where id <= 3000 order by id;
update statistics on t_few with fullscan;
set trace on;
select /*+ recompile ORDERED USE_HASH(b) PARALLEL(0) */ count(*), sum(t.id), sum(b.v) from t_few t, t_build b where cast(mod(t.id, 200) as bigint) = b.ka_bigint;
show trace;
set trace off;
select /*+ ORDERED USE_NL(b) */ count(*), sum(t.id), sum(b.v) from t_few t, t_build b where cast(mod(t.id, 200) as bigint) = b.ka_bigint;


evaluate 'Case 25: the filter of the CAST drops the first 1,000 rows and none of the 2,000 after them, it is taken off; result = nested loop join';
set trace on;
select /*+ recompile ORDERED USE_HASH(b) PARALLEL(0) */ count(*), sum(t.id), sum(b.v) from t_few t, t_build b where cast(t.n as bigint) = b.ka_bigint;
show trace;
set trace off;
select /*+ ORDERED USE_NL(b) */ count(*), sum(t.id), sum(b.v) from t_few t, t_build b where cast(t.n as bigint) = b.ka_bigint;


evaluate 'Case 26: the filter of the first CAST drops none of the first 500 rows and each of the others, both filters stay; result = nested loop join';
set trace on;
select /*+ recompile ORDERED USE_HASH(b, c) PARALLEL(0) */ count(*), sum(p.v), sum(b.v), sum(c.v) from t_probe p, t_build b, t_build c where cast(greatest(p.id - 400, 1) as bigint) = b.ka_bigint and cast(mod(p.ca * 3, 1000) as bigint) = c.ka_bigint;
show trace;
set trace off;
select /*+ ORDERED USE_NL(b, c) */ count(*), sum(p.v), sum(b.v), sum(c.v) from t_probe p, t_build b, t_build c where cast(greatest(p.id - 400, 1) as bigint) = b.ka_bigint and cast(mod(p.ca * 3, 1000) as bigint) = c.ka_bigint;


evaluate 'Case 27: a scan of 3,000 rows, the filters of both CASTs drop too few and are taken off; result = nested loop join';
set trace on;
select /*+ recompile ORDERED USE_HASH(b, c) PARALLEL(0) */ count(*), sum(t.id), sum(b.v), sum(c.v) from t_few t, t_build b, t_build c where cast(mod(t.id, 200) as bigint) = b.ka_bigint and cast(mod(t.id * 3, 200) as bigint) = c.ka_bigint;
show trace;
set trace off;
select /*+ ORDERED USE_NL(b, c) */ count(*), sum(t.id), sum(b.v), sum(c.v) from t_few t, t_build b, t_build c where cast(mod(t.id, 200) as bigint) = b.ka_bigint and cast(mod(t.id * 3, 200) as bigint) = c.ka_bigint;


evaluate 'Case 28: a scan of 3,000 rows, the filter of the CAST drops half of them and is taken off, that of the integer key behind it stays; result = nested loop join';
set trace on;
select /*+ recompile ORDERED USE_HASH(b, c) PARALLEL(0) */ count(*), sum(t.id), sum(b.v), sum(c.v) from t_few t, t_build b, t_build c where cast(mod(t.id, 200) as bigint) = b.ka_bigint and mod(t.id * 3, 200) = c.ka;
show trace;
set trace off;
select /*+ ORDERED USE_NL(b, c) */ count(*), sum(t.id), sum(b.v), sum(c.v) from t_few t, t_build b, t_build c where cast(mod(t.id, 200) as bigint) = b.ka_bigint and mod(t.id * 3, 200) = c.ka;


evaluate 'Case 29: a key that writes and reads a CFILE gets no filter; result = nested loop join';
set trace on;
select /*+ recompile ORDERED USE_HASH(b) PARALLEL(0) */ count(*), sum(t.id), sum(b.v) from t_few t, t_build b where t.id <= 300 and cfile_to_char(char_to_cfile(cast(t.id as varchar(20)))) = cast(b.ka as varchar(20));
show trace;
set trace off;
select /*+ ORDERED USE_NL(b) */ count(*), sum(t.id), sum(b.v) from t_few t, t_build b where t.id <= 300 and cfile_to_char(char_to_cfile(cast(t.id as varchar(20)))) = cast(b.ka as varchar(20));


drop table t_build, t_probe, t_group, t_limit, t_limit_build, t_string, t_string_build, t_wide, t_wide_build, t_unknown, t_period, t_long, t_day, t_few;
