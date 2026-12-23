/**
 *  This test case verifies CBRD-29302: Apply hash join runtime filters to expression join keys
 *
 *  A probe key that is an expression over the columns of one scan now gets a runtime filter on that scan, as a
 *  column key does. The rows that have no partner are dropped by the scan and no longer reach the probe. Integer
 *  additions, subtractions, multiplications, and MOD are computed for a batch of rows, other expressions row by row.
 *  A row whose expression fails passes the filter, so that only the join decides whether the statement fails.
 *
 *  Each case is judged by its result, which must equal the result of the same join run as a nested loop join, and by
 *  the RUNTIME FILTER line of the trace. CTP masks the digits of a trace, so only its words are compared.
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
 *    Case 11: no filter for a key over two tables and for a LEFT OUTER JOIN
 */

drop table if exists t_bld, t_prb, t_grp, t_lim, t_lbld, t_str, t_sbld;

-- 100 build rows, ka holds 1..100
create table t_bld (ka int, kbig bigint, grp int, v int);
insert into t_bld select rownum, rownum, mod(rownum, 5), rownum from db_class a, db_class b limit 100;

-- 6,000 probe rows, more than the 4,096 rows after which a filter that drops too little is taken off, on more pages
-- than the parallel_scan_page_threshold that test_mode=yes lowers from 256 to 32, so that the PARALLEL(4) queries scan
-- them in parallel workers.
-- mod(ca * cb, 1000) finds a partner in one row of ten, mod(ca * cb, 200) in one row of two. Every eleventh cb is NULL
create table t_prb (id int primary key, ca int, cb int, grp int, v int, pad varchar(200));
insert into t_prb
  select rownum, rownum, case when mod(rownum, 11) = 0 then null else 7 end, mod(rownum, 5), rownum, repeat('p', 200)
  from db_class a, db_class b, db_class c limit 6000;

create table t_grp (gid int primary key, gv int);
insert into t_grp select rownum - 1, rownum * 10 from db_class limit 5;

update statistics on t_bld, t_prb, t_grp with fullscan;


evaluate 'Case 1: MOD over an INT product with NULL operands gets a filter; result = nested loop join';
set trace on;
select /*+ recompile ORDERED USE_HASH(b) PARALLEL(0) */ count(*), sum(p.v), sum(b.v) from t_prb p, t_bld b where mod(p.ca * p.cb, 1000) = b.ka;
show trace;
set trace off;
select /*+ ORDERED USE_HASH(b) PARALLEL(4) */ count(*), sum(p.v), sum(b.v) from t_prb p, t_bld b where mod(p.ca * p.cb, 1000) = b.ka;
select /*+ ORDERED USE_NL(b) */ count(*), sum(p.v), sum(b.v) from t_prb p, t_bld b where mod(p.ca * p.cb, 1000) = b.ka;


evaluate 'Case 2: a CAST of the same key, evaluated row by row, gets a filter; result = nested loop join';
set trace on;
select /*+ recompile ORDERED USE_HASH(b) PARALLEL(0) */ count(*), sum(p.v), sum(b.v) from t_prb p, t_bld b where cast(mod(p.ca * p.cb, 1000) as bigint) = b.kbig;
show trace;
set trace off;
select /*+ ORDERED USE_HASH(b) PARALLEL(4) */ count(*), sum(p.v), sum(b.v) from t_prb p, t_bld b where cast(mod(p.ca * p.cb, 1000) as bigint) = b.kbig;
select /*+ ORDERED USE_NL(b) */ count(*), sum(p.v), sum(b.v) from t_prb p, t_bld b where cast(mod(p.ca * p.cb, 1000) as bigint) = b.kbig;


evaluate 'Case 3: half of the rows join, the filter of the integer key stays and that of the CAST is taken off; result = nested loop join';
set trace on;
select /*+ recompile ORDERED USE_HASH(b) PARALLEL(0) */ count(*), sum(p.v), sum(b.v) from t_prb p, t_bld b where mod(p.ca * p.cb, 200) = b.ka;
show trace;
select /*+ recompile ORDERED USE_HASH(b) PARALLEL(0) */ count(*), sum(p.v), sum(b.v) from t_prb p, t_bld b where cast(mod(p.ca * p.cb, 200) as bigint) = b.kbig;
show trace;
set trace off;
select /*+ ORDERED USE_NL(b) */ count(*), sum(p.v), sum(b.v) from t_prb p, t_bld b where mod(p.ca * p.cb, 200) = b.ka;


evaluate 'Case 4: a zero divisor, a minimum value with the divisor -1, SMALLINT and BIGINT operands; result = nested loop join';
create table t_lim (id int, ca int, cb int, sa smallint, sb smallint, la bigint, lb bigint);
insert into t_lim values (1, 5, 0, 5, 0, 5, 0);
insert into t_lim values (2, -2147483648, -1, -32768, -1, -9223372036854775808, -1);
insert into t_lim values (3, -7, 3, -7, 3, -7, 3);
insert into t_lim values (4, 7, -3, 7, -3, 7, -3);
insert into t_lim values (5, null, 3, null, 3, null, 3);
insert into t_lim values (6, 7, null, 7, null, 7, null);
insert into t_lim values (7, 100, 99, 100, 99, 100, 99);
insert into t_lim values (8, 100, 33, 100, 33, 100, 33);
insert into t_lim values (9, 77, 50, 77, 50, 77, 50);
create table t_lbld (k int);
insert into t_lbld values (5), (0), (-1), (1);
set trace on;
select /*+ recompile ORDERED USE_HASH(b) PARALLEL(0) */ t.id, b.k from t_lim t, t_lbld b where mod(t.ca, t.cb) = b.k order by t.id;
show trace;
set trace off;
select /*+ ORDERED USE_NL(b) */ t.id, b.k from t_lim t, t_lbld b where mod(t.ca, t.cb) = b.k order by t.id;
select /*+ ORDERED USE_HASH(b) */ t.id, b.k from t_lim t, t_lbld b where mod(t.sa, t.sb) = b.k order by t.id;
select /*+ ORDERED USE_NL(b) */ t.id, b.k from t_lim t, t_lbld b where mod(t.sa, t.sb) = b.k order by t.id;
select /*+ ORDERED USE_HASH(b) */ t.id, b.k from t_lim t, t_lbld b where mod(t.la, t.lb) = b.k order by t.id;
select /*+ ORDERED USE_NL(b) */ t.id, b.k from t_lim t, t_lbld b where mod(t.la, t.lb) = b.k order by t.id;


evaluate 'Case 5: string keys with trailing spaces and with a case-insensitive collation; result = nested loop join';
create table t_str (id int, sa varchar(10), sb char(5), si varchar(10) collate utf8_en_ci);
insert into t_str values (1, 'a', 'x', 'a'), (2, 'A', 'x', 'A'), (3, 'b', 'y ', 'b'), (4, null, 'x', null), (5, 'zz', 'zz', 'zz');
create table t_sbld (k varchar(20), ki varchar(20) collate utf8_en_ci);
-- sb is char(5), so concat () keeps the spaces that pad it, and k holds one value with them and one without
insert into t_sbld values ('a-x    ', 'A-'), ('b-y', 'B-');
set trace on;
select /*+ recompile ORDERED USE_HASH(b) PARALLEL(0) */ t.id, t.sa, b.k from t_str t, t_sbld b where concat(t.sa, '-', t.sb) = b.k order by t.id;
show trace;
set trace off;
select /*+ ORDERED USE_NL(b) */ t.id, t.sa, b.k from t_str t, t_sbld b where concat(t.sa, '-', t.sb) = b.k order by t.id;
select /*+ ORDERED USE_HASH(b) */ t.id, t.si, b.ki from t_str t, t_sbld b where concat(t.si, '-') = b.ki order by t.id;
select /*+ ORDERED USE_NL(b) */ t.id, t.si, b.ki from t_str t, t_sbld b where concat(t.si, '-') = b.ki order by t.id;


evaluate 'Case 6: a key column of the outer scan together with an expression key of the inner scan; result = nested loop join';
set trace on;
select /*+ recompile ORDERED USE_NL(p) USE_HASH(b) PARALLEL(0) */ count(*), sum(p.v), sum(b.v) from t_grp g, t_prb p, t_bld b where p.grp = g.gid and mod(p.ca * p.cb, 1000) = b.ka and g.gid = b.grp;
show trace;
set trace off;
select /*+ ORDERED USE_NL(p, b) */ count(*), sum(p.v), sum(b.v) from t_grp g, t_prb p, t_bld b where p.grp = g.gid and mod(p.ca * p.cb, 1000) = b.ka and g.gid = b.grp;


-- the group 99 of the overflowing row is not in t_grp. Case 8 reads the same row
evaluate 'Case 7: a row whose key overflows is dropped by an earlier join; result = nested loop join, no error';
insert into t_prb values (6001, 2147483647, 2, 99, 0, null);
select /*+ ORDERED USE_NL(g) USE_HASH(b) */ count(*), sum(p.v), sum(b.v) from t_prb p, t_grp g, t_bld b where g.gid = p.grp and mod(p.ca * p.cb, 1000) = b.ka;
select /*+ ORDERED USE_NL(g, b) */ count(*), sum(p.v), sum(b.v) from t_prb p, t_grp g, t_bld b where g.gid = p.grp and mod(p.ca * p.cb, 1000) = b.ka;


evaluate 'Case 8: a row whose key overflows reaches the hash join; both joins fail with the same error';
select /*+ ORDERED USE_HASH(b) */ count(*) from t_prb p, t_bld b where mod(p.ca * p.cb, 1000) = b.ka;
select /*+ ORDERED USE_NL(b) */ count(*) from t_prb p, t_bld b where mod(p.ca * p.cb, 1000) = b.ka;
delete from t_prb where id = 6001;


evaluate 'Case 9: host variables in the key, with the plan reused for a second set of values; result = nested loop join';
prepare q_hash from 'select /*+ ORDERED USE_HASH(b) */ count(*), sum(p.v), sum(b.v) from t_prb p, t_bld b where mod(p.ca * ?, ?) = b.ka';
execute q_hash using 7, 1000;
execute q_hash using 11, 1700;
deallocate prepare q_hash;
prepare q_nl from 'select /*+ ORDERED USE_NL(b) */ count(*), sum(p.v), sum(b.v) from t_prb p, t_bld b where mod(p.ca * ?, ?) = b.ka';
execute q_nl using 7, 1000;
execute q_nl using 11, 1700;
deallocate prepare q_nl;


evaluate 'Case 10: an EXISTS subquery joined on an expression gets a filter; result = the same join on the distinct build keys';
set trace on;
select /*+ recompile PARALLEL(0) */ count(*), sum(p.v) from t_prb p where exists (select /*+ USE_HASH */ 1 from t_bld b where b.ka = mod(p.ca * p.cb, 1000));
show trace;
set trace off;
select /*+ ORDERED USE_NL(b) */ count(*), sum(p.v) from t_prb p, t_bld b where b.ka = mod(p.ca * p.cb, 1000);


evaluate 'Case 11: no filter for a key over two tables and for a LEFT OUTER JOIN; result = nested loop join';
set trace on;
select /*+ recompile ORDERED USE_NL(g) USE_HASH(b) PARALLEL(0) */ count(*), sum(p.v), sum(b.v) from t_prb p, t_grp g, t_bld b where g.gid = p.grp and mod(p.ca * p.cb, 1000) + g.gv = b.ka;
show trace;
select /*+ recompile ORDERED USE_HASH(b) PARALLEL(0) */ count(*), sum(p.v), sum(b.v) from t_prb p left outer join t_bld b on mod(p.ca * p.cb, 1000) = b.ka;
show trace;
set trace off;
select /*+ ORDERED USE_NL(g, b) */ count(*), sum(p.v), sum(b.v) from t_prb p, t_grp g, t_bld b where g.gid = p.grp and mod(p.ca * p.cb, 1000) + g.gv = b.ka;
select /*+ ORDERED USE_NL(b) */ count(*), sum(p.v), sum(b.v) from t_prb p left outer join t_bld b on mod(p.ca * p.cb, 1000) = b.ka;


drop table t_bld, t_prb, t_grp, t_lim, t_lbld, t_str, t_sbld;
