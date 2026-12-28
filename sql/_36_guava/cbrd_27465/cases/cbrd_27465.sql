/**
 *  This test case verifies CBRD-27465: memoize and first-key stop for the inner
 *  of an unnested NL SEMI / ANTI JOIN (follow-up of CBRD-26872).
 *
 *  CBRD-26872 unnests WHERE [NOT] EXISTS / [NOT] IN into an NL semi / anti join.
 *  The subquery form had two devices the unnested form lost: the LIMIT 1 the
 *  rewriter adds (a key limit of 1 on the inner index scan, so the btree stops
 *  at the first key) and the subquery result cache. The NL-join memoize (CBRD-26345)
 *  also skipped semi / anti inners. An EXISTS whose correlated column has few
 *  distinct values therefore re-read the whole key range for every outer row.
 *
 *  The fix (engine PR #7991) gives the semi / anti inner index scan a key limit
 *  of 1 and a match-only memoize mode
 *  that remembers, per outer key, whether the inner matched. "show trace" shows
 *  a MEMOIZE line under the inner scan of a semi / anti join.
 *
 *  CTP runs SQL tests with test_mode=yes, which masks volatile trace values
 *  (time, readkeys, hit / miss, size) and identifier digits to '?'. The
 *  assertions are therefore the MEMOIZE line, the plan shape (semi join /
 *  anti join, index scan, rewritten query) and the result parity below.
 *
 *  Correctness: each case compares the results of its unnested queries with the
 *  same queries under the NO_UNNEST hint (nested subquery, no memoize), and some
 *  cases also with memoize off. Equal results show that the cached match or
 *  no-match answer is applied to the right outer rows.
 *
 *  Coverage:
 *    Case 1:  EXISTS -> NL semi join, MEMOIZE line, result = NO_UNNEST
 *    Case 2:  NOT EXISTS -> NL anti join, MEMOIZE line, result = NO_UNNEST
 *    Case 3:  correlated IN -> NL semi join, memoized (the ON is synthesized
 *             from the IN operands)
 *    Case 4:  correlated NOT IN on NOT NULL columns -> NL anti join, memoized
 *    Case 5:  inner with a data filter (column not in the index): still
 *             memoized, key limit not applied (the filter could reject the
 *             first key), result = NO_UNNEST
 *    Case 6:  key filter that rejects every key: semi = 0, anti = all rows,
 *             memoized in both (the anti survive path re-enters the inner and
 *             must not record a second "no match" per outer row)
 *    Case 7:  anti join over keys that match and keys that do not, row list,
 *             a cached no-match after a cached match emits the outer row once
 *    Case 8:  NULL correlation value never matches, anti keeps the row
 *    Case 9:  semi / anti inner followed by another join
 *    Case 12: unique inner, which turns the semi join into an NL inner join; each
 *             of the 5000 probe keys comes four times: its memo is kept under a 4M
 *             budget (the hit ratio is judged only after the inserts stop,
 *             CBRD-28032), result unchanged
 *    Case 13: memoize_memory_limit=0: falls back, no MEMOIZE line, result unchanged
 *    Case 14: partitioned inner: one memo across the partitions (CBRD-24541 shape)
 *    Case 15: partitioned outer x partitioned inner, a key present in two
 *             inner partitions is emitted once, then a semi inner with a join to a
 *             partitioned table
 *    Case 16: partitioned outer whose two partitions hold the same keys: a plain
 *             NL inner without partitions and a semi / anti inner keep one memo
 *             across the outer partitions (the MEMOIZE line needs the hits of the
 *             second outer partition), a partitioned plain NL inner walked per
 *             outer row gives the result of memoize off
 *    Case 17: key filter on the third index column rejects the first keys of each
 *             range: the key limit of 1 counts only keys that pass the key filter
 *    Case 18: an anti inner whose outer survives, and a semi inner that replays a
 *             cached match, each followed by another NL join that is memoized too
 *    Case 19: semi / anti inner before and after a left outer join, with a WHERE
 *             term on the outer-joined table
 *    Case 20: partitioned inner where no outer key matches: the no-match recorded
 *             after the last partition is what the MEMOIZE line comes from
 *    Case 21: range partitioned inner, one key only in the first partition and one
 *             only in the last
 *    Case 22: correlation column that is the partition key of the inner, with
 *             keys outside every partition and NULL keys
 *    Case 23: inner without an index (heap scan) and an empty inner table
 *    Case 24: correlated subquery in the select list, evaluated for each surviving
 *             or matched outer row
 *    Case 25: NULL-safe equality as the correlation, NULL keys on both sides
 *    Case 26: anti inner whose outer rows all survive, 400 keys of 50 rows each
 *             under a 256K budget: one no-match entry per key keeps the memo
 *    Case 27: semi / anti inner whose probe keys hardly repeat: the hit ratio
 *             gives the memo up under a small budget, a large budget keeps it
 *    Case 28: class hierarchy (ALL superclass) as the semi / anti inner, keys only
 *             in the subclass: no memo for such an inner, no MEMOIZE line; and a
 *             class hierarchy after a partitioned plain NL inner, memoize on = off
 *    Case 29: two unnested subqueries in one query, and an anti inner followed by
 *             a partitioned table join
 *    Case 30: a prepared statement executed again with other host variable values
 *    Case 31: outer table scanned in parallel: the workers memoize the semi /
 *             anti inner
 *    Case 32: SELECT ... FOR UPDATE locks only the outer table: the semi inner
 *             is still memoized, result unchanged
 */

drop table if exists subquery_big;
drop table if exists subquery_small;

-- subquery_big: 20000 rows in about 70 heap pages, past the parallel heap scan threshold of 32 pages under CTP,
-- so that its scan runs in parallel in Case 31, the only case without the parallel(0) hint
create table subquery_big (col1 int, col2 char(1), col3 int, col4 char(1), col5 int primary key, col6 int);
insert into subquery_big
select mod(rownum,5000)+1, chr(65+mod(rownum,26)), mod(rownum,2500)+999, chr(65+mod(rownum,3)), rownum, mod(rownum,3)+1
  from db_class a, db_class b, db_class c, db_class d limit 20000;
create table subquery_small (col1 int primary key, col2 char(1), col3 int, col4 char(1), col5 char(1), col6 int);
insert into subquery_small
select rownum, chr(65+mod(rownum,26)), rownum+99999, chr(65+mod(rownum,26)), chr(65+mod(rownum,3)), mod(rownum,3)+1
  from db_class a, db_class b, db_class c, db_class d limit 5000;
create index idx_col2_col1_col3 on subquery_small (col2, col1, col3);
update statistics on all classes with fullscan;

-- every query has recompile, so that it gets its plan under the memoize_memory_limit set at that point, and
-- parallel(0) except in Case 31: the memo of a parallel scan lives in each worker. 2M is the budget of every
-- case that sets no other one.
set trace on;
set system parameters 'memoize_memory_limit=2M';


evaluate 'Case 1: EXISTS, unnested -> NL semi join with a MEMOIZE line; result = NO_UNNEST';
select /*+ recompile parallel(0) USE_NL */ count(*) from subquery_big a where exists (select 'X' from subquery_small where col2=a.col4);
show trace;
-- nested reference: result must match the block above
select /*+ recompile parallel(0) */ count(*) from subquery_big a where exists (select /*+ NO_UNNEST */ 'X' from subquery_small where col2=a.col4);


evaluate 'Case 2: NOT EXISTS, unnested -> NL anti join with a MEMOIZE line; result = NO_UNNEST';
select /*+ recompile parallel(0) USE_NL */ count(*) from subquery_big a where not exists (select 'X' from subquery_small where col2=a.col4);
show trace;
select /*+ recompile parallel(0) */ count(*) from subquery_big a where not exists (select /*+ NO_UNNEST */ 'X' from subquery_small where col2=a.col4);


evaluate 'Case 3: correlated IN -> NL semi join, memoized; result = NO_UNNEST';
-- the IN forms carry no join predicate of their own: the ON is 'in_inner.g = in_outer.g' synthesized
-- from the IN operands plus the correlated WHERE. The outer has 15 (k, g) pairs and the 12 inner
-- rows cover 9 of them, so both the semi and the anti side keep rows (15 memo keys).
drop table if exists in_outer;
drop table if exists in_inner;
create table in_outer (a int primary key, k int not null, g int not null);
insert into in_outer select rownum, mod(rownum, 3), mod(rownum, 5) from db_class a, db_class b, db_class c limit 600;
create table in_inner (a int primary key, k int not null, g int not null);
insert into in_inner select rownum, mod(rownum, 3), mod(rownum, 7) from db_class a, db_class b limit 12;
create index i_in_inner_k_g on in_inner (k, g);
update statistics on all classes with fullscan;
select /*+ recompile parallel(0) */ count(*), min(k), max(g) from in_outer o where o.g in (select i.g from in_inner i where i.k = o.k);
show trace;
select /*+ recompile parallel(0) */ count(*), min(k), max(g) from in_outer o where o.g in (select /*+ NO_UNNEST */ i.g from in_inner i where i.k = o.k);


evaluate 'Case 4: correlated NOT IN on NOT NULL columns -> NL anti join, memoized; result = NO_UNNEST';
-- NOT IN unnests only when both operands are NOT NULL (a NULL on either side would make NOT IN unknown).
select /*+ recompile parallel(0) */ count(*), min(k), max(g) from in_outer o where o.g not in (select i.g from in_inner i where i.k = o.k);
show trace;
select /*+ recompile parallel(0) */ count(*), min(k), max(g) from in_outer o where o.g not in (select /*+ NO_UNNEST */ i.g from in_inner i where i.k = o.k);
-- row list: the anti-joined rows must be exactly the nested ones
select /*+ recompile parallel(0) */ a, k, g from in_outer o where o.g not in (select i.g from in_inner i where i.k = o.k) and a <= 40 order by 1;
select /*+ recompile parallel(0) */ a, k, g from in_outer o where o.g not in (select /*+ NO_UNNEST */ i.g from in_inner i where i.k = o.k) and a <= 40 order by 1;
drop table in_outer;
drop table in_inner;


evaluate 'Case 5: data filter on a non-index column: memoized, no key limit; result = NO_UNNEST';
-- for col2 'B' the first index key (col1 = 1) has col6 = 2 and fails the filter: a key limit of 1 would stop
-- there and lose the match on a later key
-- col6 is not in idx_col2_col1_col3, so the inner keeps a data filter that can reject the first key;
-- the key limit of 1 is withheld for such an inner, the memoize still applies.
select /*+ recompile parallel(0) USE_NL */ count(*) from subquery_big a where exists (select 1 from subquery_small where col2=a.col4 and col6=3);
show trace;
select /*+ recompile parallel(0) */ count(*) from subquery_big a where exists (select /*+ NO_UNNEST */ 1 from subquery_small where col2=a.col4 and col6=3);
select /*+ recompile parallel(0) USE_NL */ count(*) from subquery_big a where not exists (select 1 from subquery_small where col2=a.col4 and col6=3);
select /*+ recompile parallel(0) */ count(*) from subquery_big a where not exists (select /*+ NO_UNNEST */ 1 from subquery_small where col2=a.col4 and col6=3);


evaluate 'Case 6: key filter that rejects every key: semi = 0, anti = all rows, memoized in both';
select /*+ recompile parallel(0) USE_NL */ count(*) from subquery_big a where exists (select 1 from subquery_small where col2=a.col4 and col1 < 0);
show trace;
select /*+ recompile parallel(0) USE_NL */ count(*) from subquery_big a where not exists (select 1 from subquery_small where col2=a.col4 and col1 < 0);
show trace;
select /*+ recompile parallel(0) */ count(*) from subquery_big a where exists (select /*+ NO_UNNEST */ 1 from subquery_small where col2=a.col4 and col1 < 0);
select /*+ recompile parallel(0) */ count(*) from subquery_big a where not exists (select /*+ NO_UNNEST */ 1 from subquery_small where col2=a.col4 and col1 < 0);


evaluate 'Case 7: anti join over keys that match and keys that do not; a cached no-match after a cached match emits the outer row once';
drop table if exists mix_outer;
drop table if exists mix_inner;
create table mix_outer (a int primary key, k int);
insert into mix_outer select rownum, mod(rownum, 5) from db_class a, db_class b, db_class c limit 300;
create table mix_inner (a int primary key, k int);
insert into mix_inner select rownum, mod(rownum, 5) from db_class a, db_class b limit 40;
delete from mix_inner where k = 4;
create index i_mix_inner_k on mix_inner (k);
update statistics on all classes with fullscan;
select /*+ recompile parallel(0) */ count(*), min(k), max(k) from mix_outer o where not exists (select 1 from mix_inner i where i.k = o.k);
show trace;
select /*+ recompile parallel(0) */ count(*), min(k), max(k) from mix_outer o where not exists (select /*+ NO_UNNEST */ 1 from mix_inner i where i.k = o.k);
select /*+ recompile parallel(0) */ a, k from mix_outer o where not exists (select 1 from mix_inner i where i.k = o.k) and a <= 60 order by 1;
select /*+ recompile parallel(0) */ a, k from mix_outer o where not exists (select /*+ NO_UNNEST */ 1 from mix_inner i where i.k = o.k) and a <= 60 order by 1;
select /*+ recompile parallel(0) */ count(*) from mix_outer o where exists (select 1 from mix_inner i where i.k = o.k);
select /*+ recompile parallel(0) */ count(*) from mix_outer o where exists (select /*+ NO_UNNEST */ 1 from mix_inner i where i.k = o.k);
drop table mix_outer;
drop table mix_inner;


evaluate 'Case 8: NULL correlation value never matches; anti keeps the row';
insert into subquery_big values (1, 'A', 1, NULL, 30001, 1);
insert into subquery_big values (2, 'B', 2, NULL, 30002, 2);
select /*+ recompile parallel(0) USE_NL */ count(*) from subquery_big a where exists (select 1 from subquery_small where col2=a.col4);
select /*+ recompile parallel(0) */ count(*) from subquery_big a where exists (select /*+ NO_UNNEST */ 1 from subquery_small where col2=a.col4);
select /*+ recompile parallel(0) USE_NL */ count(*) from subquery_big a where not exists (select 1 from subquery_small where col2=a.col4);
show trace;
select /*+ recompile parallel(0) */ count(*) from subquery_big a where not exists (select /*+ NO_UNNEST */ 1 from subquery_small where col2=a.col4);
delete from subquery_big where col5 in (30001, 30002);


evaluate 'Case 9: semi / anti inner followed by another join';
select /*+ recompile parallel(0) USE_NL USE_HASH(b) */ count(*) from subquery_big a, subquery_small b where a.col1=b.col1 and b.col6=2 and exists (select 1 from subquery_small c where c.col2=a.col4);
show trace;
select /*+ recompile parallel(0) */ count(*) from subquery_big a, subquery_small b where a.col1=b.col1 and b.col6=2 and exists (select /*+ NO_UNNEST */ 1 from subquery_small c where c.col2=a.col4);
select /*+ recompile parallel(0) USE_NL USE_HASH(b) */ count(*) from subquery_big a, subquery_small b where a.col1=b.col1 and b.col6=2 and not exists (select 1 from subquery_small c where c.col2=a.col4);
select /*+ recompile parallel(0) */ count(*) from subquery_big a, subquery_small b where a.col1=b.col1 and b.col6=2 and not exists (select /*+ NO_UNNEST */ 1 from subquery_small c where c.col2=a.col4);


evaluate 'Case 12: unique inner, which turns the semi join into an NL inner join; each of the 5000 probe keys comes four times: memoize kept under a 4M budget (the hit ratio is judged only after the inserts stop, CBRD-28032), result unchanged';
-- the plan is an NL inner join: the unique inner turns the semi join into an inner join.
-- 5000 keys hold about 1.2MB: with 4M every key is stored, the inserts never stop, and the hit
-- ratio that is judged only after the inserts stop (CBRD-28032) never gives the memo up
set system parameters 'memoize_memory_limit=4M';
select /*+ recompile parallel(0) USE_NL */ count(*) from subquery_big a where exists (select 1 from subquery_small where col1=a.col1);
show trace;
select /*+ recompile parallel(0) */ count(*) from subquery_big a where exists (select /*+ NO_UNNEST */ 1 from subquery_small where col1=a.col1);
set system parameters 'memoize_memory_limit=2M';


evaluate 'Case 13: memoize_memory_limit=0: falls back, no MEMOIZE line, result unchanged';
set system parameters 'memoize_memory_limit=0';
select /*+ recompile parallel(0) USE_NL */ count(*) from subquery_big a where exists (select 'X' from subquery_small where col2=a.col4);
show trace;
select /*+ recompile parallel(0) */ count(*) from subquery_big a where exists (select /*+ NO_UNNEST */ 'X' from subquery_small where col2=a.col4);
select /*+ recompile parallel(0) USE_NL */ count(*) from subquery_big a where not exists (select 'X' from subquery_small where col2=a.col4);
show trace;
select /*+ recompile parallel(0) */ count(*) from subquery_big a where not exists (select /*+ NO_UNNEST */ 'X' from subquery_small where col2=a.col4);
set system parameters 'memoize_memory_limit=2M';


evaluate 'Case 14: partitioned inner: one memo across the partitions, MEMOIZE line, correct (CBRD-24541 shape)';
-- part_inner.a is its primary key, so the EXISTS turns into an NL inner join; Case 15 has a semi join over a partitioned inner
drop table if exists part_outer;
drop table if exists part_inner;
create table part_outer (a int, b char(10) default 'abc');
insert into part_outer (a, b) values (1, 'a'), (2, 'b'), (3, 'c'), (1, 'd');
create table part_inner (a int, b char(10) default 'abc', primary key (a)) partition by hash (a) partitions 5;
insert into part_inner (a, b) values (1, 'e'), (3, 'f');
select /*+ recompile parallel(0) */ o.a, o.b from part_outer o where exists (select b from part_inner i where i.a = o.a) order by 1, 2;
show trace;
select /*+ recompile parallel(0) */ o.a, o.b from part_outer o where not exists (select b from part_inner i where i.a = o.a) order by 1, 2;
select /*+ recompile parallel(0) */ o.a, o.b from part_outer o where exists (select /*+ NO_UNNEST */ b from part_inner i where i.a = o.a) order by 1, 2;
select /*+ recompile parallel(0) */ o.a, o.b from part_outer o where not exists (select /*+ NO_UNNEST */ b from part_inner i where i.a = o.a) order by 1, 2;
drop table part_outer;
drop table part_inner;


evaluate 'Case 15: partitioned outer x partitioned inner; a key present in two inner partitions is emitted once';
drop table if exists pout;
drop table if exists pin;
create table pout (a int primary key, k int) partition by hash (a) partitions 3;
insert into pout select rownum, mod(rownum, 5) from db_class a, db_class b, db_class c limit 300;
create table pin (a int primary key, k int) partition by hash (a) partitions 4;
insert into pin select rownum, mod(rownum, 5) from db_class a, db_class b limit 40;
delete from pin where k = 4;
create index i_pin_k on pin (k);
update statistics on all classes with fullscan;
select /*+ recompile parallel(0) */ count(*), min(o.k), max(o.k) from pout o where exists (select 1 from pin i where i.k = o.k);
show trace;
select /*+ recompile parallel(0) */ count(*), min(o.k), max(o.k) from pout o where exists (select /*+ NO_UNNEST */ 1 from pin i where i.k = o.k);
select /*+ recompile parallel(0) */ count(*), min(o.k), max(o.k) from pout o where not exists (select 1 from pin i where i.k = o.k);
show trace;
select /*+ recompile parallel(0) */ count(*), min(o.k), max(o.k) from pout o where not exists (select /*+ NO_UNNEST */ 1 from pin i where i.k = o.k);
-- semi inner followed by a join to a partitioned table
select /*+ recompile parallel(0) */ count(*) from subquery_big b, pout o where b.col1 = o.a and exists (select 1 from pin i where i.k = o.k);
select /*+ recompile parallel(0) */ count(*) from subquery_big b, pout o where b.col1 = o.a and exists (select /*+ NO_UNNEST */ 1 from pin i where i.k = o.k);
select /*+ recompile parallel(0) */ count(*) from subquery_big b, pout o where b.col1 = o.a and not exists (select 1 from pin i where i.k = o.k);
select /*+ recompile parallel(0) */ count(*) from subquery_big b, pout o where b.col1 = o.a and not exists (select /*+ NO_UNNEST */ 1 from pin i where i.k = o.k);
drop table pout;
drop table pin;


evaluate 'Case 16: partitioned outer: an unpartitioned plain NL inner and a semi / anti inner keep one memo across the outer partitions';
-- nl_outer has two range partitions that each hold the keys 0..9 once. A memo renewed for the second
-- outer partition ends with no hit and shows no MEMOIZE line. A memo kept across the partitions answers
-- every key of the second partition from the first one and shows the line. Key 0 has no inner row.
drop table if exists nl_outer;
drop table if exists nl_inner;
drop table if exists nl_pinner;
create table nl_outer (a int primary key, k int) partition by range (a) (partition p0 values less than (100), partition p1 values less than maxvalue);
insert into nl_outer select rownum, mod(rownum, 10) from db_class a, db_class b limit 10;
insert into nl_outer select rownum + 100, mod(rownum, 10) from db_class a, db_class b limit 10;
create table nl_inner (k int, v int);
insert into nl_inner select mod(rownum, 10), rownum from db_class a, db_class b limit 10;
delete from nl_inner where k = 0;
create index i_nl_inner_k on nl_inner (k);
create table nl_pinner (k int, v int) partition by hash (v) partitions 3;
insert into nl_pinner select mod(rownum, 10), rownum from db_class a, db_class b limit 30;
delete from nl_pinner where k = 0;
create index i_nl_pinner_k on nl_pinner (k);
update statistics on all classes with fullscan;
-- plain NL, unpartitioned inner: the memo filled in the first outer partition serves the second
select /*+ recompile ordered use_nl parallel(0) */ count(*), sum(i.v) from nl_outer o, nl_inner i where i.k = o.k;
show trace;
-- plain NL, partitioned inner: walked over all its partitions for each outer row (CBRD-27866) with one memo, result = memoize off
select /*+ recompile ordered use_nl parallel(0) */ count(*), sum(i.v) from nl_outer o, nl_pinner i where i.k = o.k;
set system parameters 'memoize_memory_limit=0';
select /*+ recompile ordered use_nl parallel(0) */ count(*), sum(i.v) from nl_outer o, nl_pinner i where i.k = o.k;
set system parameters 'memoize_memory_limit=2M';
-- semi inner without partitions and anti inner with partitions: the match memo spans the outer partitions
select /*+ recompile parallel(0) */ count(*), min(o.k), max(o.k) from nl_outer o where exists (select 1 from nl_inner i where i.k = o.k);
show trace;
select /*+ recompile parallel(0) */ count(*), min(o.k), max(o.k) from nl_outer o where exists (select /*+ NO_UNNEST */ 1 from nl_inner i where i.k = o.k);
select /*+ recompile parallel(0) */ a, k from nl_outer o where not exists (select 1 from nl_pinner i where i.k = o.k) order by 1;
show trace;
-- trace goes off before the last query: the plan of a traced query that no show trace reads stays in the
-- session, and a later show trace over a cached plan would print it
set trace off;
select /*+ recompile parallel(0) */ a, k from nl_outer o where not exists (select /*+ NO_UNNEST */ 1 from nl_pinner i where i.k = o.k) order by 1;
drop table nl_outer;
drop table nl_inner;
drop table nl_pinner;


evaluate 'Case 17: key filter on the third index column rejects the first keys of every range; the key limit of 1 counts only keys that pass it; result = NO_UNNEST';
-- col3 is the third column of idx_col2_col1_col3 and col1 is not bound, so a term on col3 is a key filter, not a range.
-- col3 = col1 + 99999. With col3 >= 100100 the first keys of every col2 range fail the filter and a later key passes.
-- With col3 >= 104993 only col1 4994 to 5000 pass: col2 'C' has such a key, 'A' and 'B' have none.
-- Memoize off first: every outer row probes the inner and its key limit starts again.
set trace on;
set system parameters 'memoize_memory_limit=0';
select /*+ recompile parallel(0) USE_NL */ count(*), sum(a.col5) from subquery_big a where exists (select 1 from subquery_small where col2=a.col4 and col3 >= 100100);
show trace;
select /*+ recompile parallel(0) USE_NL */ count(*), sum(a.col5) from subquery_big a where not exists (select 1 from subquery_small where col2=a.col4 and col3 >= 100100);
select /*+ recompile parallel(0) USE_NL */ count(*), sum(a.col5) from subquery_big a where exists (select 1 from subquery_small where col2=a.col4 and col3 >= 104993);
select /*+ recompile parallel(0) USE_NL */ count(*), sum(a.col5) from subquery_big a where not exists (select 1 from subquery_small where col2=a.col4 and col3 >= 104993);
set system parameters 'memoize_memory_limit=2M';
select /*+ recompile parallel(0) USE_NL */ count(*), sum(a.col5) from subquery_big a where exists (select 1 from subquery_small where col2=a.col4 and col3 >= 104993);
show trace;
select /*+ recompile parallel(0) USE_NL */ count(*), sum(a.col5) from subquery_big a where not exists (select 1 from subquery_small where col2=a.col4 and col3 >= 104993);
show trace;
select /*+ recompile parallel(0) */ count(*), sum(a.col5) from subquery_big a where exists (select /*+ NO_UNNEST */ 1 from subquery_small where col2=a.col4 and col3 >= 100100);
select /*+ recompile parallel(0) */ count(*), sum(a.col5) from subquery_big a where not exists (select /*+ NO_UNNEST */ 1 from subquery_small where col2=a.col4 and col3 >= 100100);
select /*+ recompile parallel(0) */ count(*), sum(a.col5) from subquery_big a where exists (select /*+ NO_UNNEST */ 1 from subquery_small where col2=a.col4 and col3 >= 104993);
select /*+ recompile parallel(0) */ count(*), sum(a.col5) from subquery_big a where not exists (select /*+ NO_UNNEST */ 1 from subquery_small where col2=a.col4 and col3 >= 104993);


evaluate 'Case 18: an anti inner whose outer survives and a semi inner that replays a cached match, each followed by another NL join that is memoized too; result = NO_UNNEST = memoize off';
-- jn_outer keys 0 to 4, jn_inner has no key 4, so the anti side keeps the key 4 rows and the semi side the others.
-- ORDERED puts the semi / anti inner right after jn_outer and the join to jn_next after it, so a surviving
-- (anti) or matched (semi) outer row goes down into the jn_next join, also from a memo hit.
drop table if exists jn_outer;
drop table if exists jn_inner;
drop table if exists jn_next;
drop table if exists jn_side;
create table jn_outer (a int primary key, k int, g int);
insert into jn_outer select rownum, mod(rownum, 5), mod(rownum, 7) from db_class a, db_class b, db_class c limit 300;
create table jn_inner (a int primary key, k int, v int);
insert into jn_inner select rownum, mod(rownum, 5), rownum from db_class a, db_class b limit 40;
delete from jn_inner where k = 4;
create index i_jn_inner_k on jn_inner (k);
create table jn_next (a int primary key, k int);
insert into jn_next select rownum, mod(rownum, 5) from db_class a, db_class b limit 40;
create index i_jn_next_k on jn_next (k);
create table jn_side (a int primary key, k int);
insert into jn_side select rownum, mod(rownum, 7) from db_class a limit 14;
delete from jn_side where k >= 5;
update statistics on all classes with fullscan;
select /*+ recompile parallel(0) ordered use_nl */ count(*), sum(x.a) from jn_outer o, jn_next x where x.k = mod(o.k + 1, 5) and not exists (select 1 from jn_inner i where i.k = o.k);
show trace;
select /*+ recompile parallel(0) */ count(*), sum(x.a) from jn_outer o, jn_next x where x.k = mod(o.k + 1, 5) and not exists (select /*+ NO_UNNEST */ 1 from jn_inner i where i.k = o.k);
select /*+ recompile parallel(0) ordered use_nl */ count(*), sum(x.a) from jn_outer o, jn_next x where x.k = mod(o.k + 1, 5) and exists (select 1 from jn_inner i where i.k = o.k);
show trace;
select /*+ recompile parallel(0) */ count(*), sum(x.a) from jn_outer o, jn_next x where x.k = mod(o.k + 1, 5) and exists (select /*+ NO_UNNEST */ 1 from jn_inner i where i.k = o.k);
set system parameters 'memoize_memory_limit=0';
select /*+ recompile parallel(0) ordered use_nl */ count(*), sum(x.a) from jn_outer o, jn_next x where x.k = mod(o.k + 1, 5) and not exists (select 1 from jn_inner i where i.k = o.k);
select /*+ recompile parallel(0) ordered use_nl */ count(*), sum(x.a) from jn_outer o, jn_next x where x.k = mod(o.k + 1, 5) and exists (select 1 from jn_inner i where i.k = o.k);
set system parameters 'memoize_memory_limit=2M';


evaluate 'Case 19: semi / anti inner before and after a left outer join, with a WHERE term on the outer-joined table; result = NO_UNNEST';
-- Case 19 reads the tables of Case 18. jn_side has the keys 0 to 4 twice, so the jn_outer rows with g 5 or 6
-- find no jn_side row.
-- Without ORDERED the semi inner comes before the left outer join. With ORDERED the anti inner comes
-- last, after the left outer join, and the WHERE term on jn_side filters only the surviving rows (CBRD-27889).
select /*+ recompile parallel(0) USE_NL */ count(*), sum(o.a) from jn_outer o left outer join jn_side s on s.k = o.g where exists (select 1 from jn_inner i where i.k = o.k) and s.a is null;
show trace;
select /*+ recompile parallel(0) */ count(*), sum(o.a) from jn_outer o left outer join jn_side s on s.k = o.g where exists (select /*+ NO_UNNEST */ 1 from jn_inner i where i.k = o.k) and s.a is null;
select /*+ recompile parallel(0) ordered use_nl */ count(*), sum(o.a) from jn_outer o left outer join jn_side s on s.k = o.g and s.a > 10 where not exists (select 1 from jn_inner i where i.k = o.k) and nvl(s.a, 0) < 8;
show trace;
select /*+ recompile parallel(0) */ count(*), sum(o.a) from jn_outer o left outer join jn_side s on s.k = o.g and s.a > 10 where not exists (select /*+ NO_UNNEST */ 1 from jn_inner i where i.k = o.k) and nvl(s.a, 0) < 8;


evaluate 'Case 20: partitioned inner where no outer key matches; the MEMOIZE line comes from the no-match recorded after the last partition; result = NO_UNNEST';
-- pin has no key 4, and the term on k is not on the partition key (hash on a), so every partition is
-- scanned for a key 4 row. Hits are possible only when the no-match is recorded once after the last partition.
drop table if exists pout;
drop table if exists pin;
create table pout (a int primary key, k int) partition by hash (a) partitions 3;
insert into pout select rownum, mod(rownum, 5) from db_class a, db_class b, db_class c limit 300;
create table pin (a int primary key, k int) partition by hash (a) partitions 4;
insert into pin select rownum, mod(rownum, 5) from db_class a, db_class b limit 40;
delete from pin where k = 4;
create index i_pin_k on pin (k);
update statistics on all classes with fullscan;
select /*+ recompile parallel(0) USE_NL */ count(*), sum(o.a) from pout o where o.k >= 4 and exists (select 1 from pin i where i.k = o.k);
show trace;
select /*+ recompile parallel(0) */ count(*), sum(o.a) from pout o where o.k >= 4 and exists (select /*+ NO_UNNEST */ 1 from pin i where i.k = o.k);
select /*+ recompile parallel(0) USE_NL */ count(*), sum(o.a) from pout o where o.k >= 4 and not exists (select 1 from pin i where i.k = o.k);
show trace;
select /*+ recompile parallel(0) */ count(*), sum(o.a) from pout o where o.k >= 4 and not exists (select /*+ NO_UNNEST */ 1 from pin i where i.k = o.k);
drop table pout;
drop table pin;


evaluate 'Case 21: range partitioned inner, one key only in the first partition and one only in the last; result = NO_UNNEST';
-- rp_outer repeats the keys 1, 2 and 0. Key 2 is only in partition p0, key 1 only in p2, key 0 nowhere.
-- A no-match recorded at the end of p0 would answer the later rows of key 1 wrongly.
drop table if exists rp_outer;
drop table if exists rp_inner;
create table rp_outer (a int primary key, k int);
insert into rp_outer select rownum, mod(rownum, 3) from db_class a, db_class b limit 30;
create table rp_inner (a int primary key, k int) partition by range (a) (partition p0 values less than (100), partition p1 values less than (200), partition p2 values less than maxvalue);
insert into rp_inner values (10, 2), (11, 2), (150, 5), (151, 6), (250, 1), (251, 1);
create index i_rp_inner_k on rp_inner (k);
update statistics on all classes with fullscan;
select /*+ recompile parallel(0) USE_NL */ a, k from rp_outer o where exists (select 1 from rp_inner i where i.k = o.k) order by 1;
show trace;
select /*+ recompile parallel(0) */ a, k from rp_outer o where exists (select /*+ NO_UNNEST */ 1 from rp_inner i where i.k = o.k) order by 1;
select /*+ recompile parallel(0) USE_NL */ a, k from rp_outer o where not exists (select 1 from rp_inner i where i.k = o.k) order by 1;
show trace;
select /*+ recompile parallel(0) */ a, k from rp_outer o where not exists (select /*+ NO_UNNEST */ 1 from rp_inner i where i.k = o.k) order by 1;
drop table rp_outer;
drop table rp_inner;


evaluate 'Case 22: correlation column that is the partition key of the inner, with keys outside every partition and NULL keys; result = NO_UNNEST';
-- pk_inner is partitioned on k into p0 (k below 2) and p1 (k below 4), so each outer row probes only the partition
-- of its key. The outer keys 4 and NULL fall in no partition.
drop table if exists pk_outer;
drop table if exists pk_inner;
create table pk_outer (a int primary key, k int);
insert into pk_outer select rownum, mod(rownum, 5) from db_class a, db_class b, db_class c limit 300;
insert into pk_outer values (1001, null), (1002, null), (1003, null);
create table pk_inner (a int, k int) partition by range (k) (partition p0 values less than (2), partition p1 values less than (4));
insert into pk_inner select rownum, mod(rownum, 4) from db_class a limit 20;
create index i_pk_inner_k on pk_inner (k);
update statistics on all classes with fullscan;
select /*+ recompile parallel(0) USE_NL */ count(*), sum(o.a) from pk_outer o where exists (select 1 from pk_inner r where r.k = o.k);
show trace;
select /*+ recompile parallel(0) */ count(*), sum(o.a) from pk_outer o where exists (select /*+ NO_UNNEST */ 1 from pk_inner r where r.k = o.k);
select /*+ recompile parallel(0) USE_NL */ count(*), sum(o.a) from pk_outer o where not exists (select 1 from pk_inner r where r.k = o.k);
show trace;
select /*+ recompile parallel(0) */ count(*), sum(o.a) from pk_outer o where not exists (select /*+ NO_UNNEST */ 1 from pk_inner r where r.k = o.k);
drop table pk_inner;


evaluate 'Case 23: inner without an index (heap scan) and an empty inner table; memoized; result = NO_UNNEST';
-- Case 23 reads pk_outer of Case 22, which has NULL keys. hp_inner has no index, em_inner has no rows.
drop table if exists hp_inner;
drop table if exists em_inner;
create table hp_inner (a int, k int);
insert into hp_inner select rownum, mod(rownum, 5) from db_class a, db_class b limit 40;
delete from hp_inner where k = 4;
create table em_inner (a int primary key, k int);
create index i_em_inner_k on em_inner (k);
update statistics on all classes with fullscan;
select /*+ recompile parallel(0) USE_NL */ count(*), sum(o.a) from pk_outer o where not exists (select 1 from hp_inner i where i.k = o.k);
show trace;
select /*+ recompile parallel(0) */ count(*), sum(o.a) from pk_outer o where not exists (select /*+ NO_UNNEST */ 1 from hp_inner i where i.k = o.k);
select /*+ recompile parallel(0) USE_NL */ count(*), sum(o.a) from pk_outer o where exists (select 1 from hp_inner i where i.k = o.k);
select /*+ recompile parallel(0) */ count(*), sum(o.a) from pk_outer o where exists (select /*+ NO_UNNEST */ 1 from hp_inner i where i.k = o.k);
select /*+ recompile parallel(0) USE_NL */ count(*), sum(o.a) from pk_outer o where not exists (select 1 from em_inner e where e.k = o.k);
show trace;
select /*+ recompile parallel(0) */ count(*), sum(o.a) from pk_outer o where not exists (select /*+ NO_UNNEST */ 1 from em_inner e where e.k = o.k);
select /*+ recompile parallel(0) USE_NL */ count(*), sum(o.a) from pk_outer o where exists (select 1 from em_inner e where e.k = o.k);
select /*+ recompile parallel(0) */ count(*), sum(o.a) from pk_outer o where exists (select /*+ NO_UNNEST */ 1 from em_inner e where e.k = o.k);
drop table hp_inner;
drop table em_inner;


evaluate 'Case 24: correlated subquery in the select list, evaluated for each surviving or matched outer row, also on a memo hit; result = NO_UNNEST';
-- Case 24 reads jn_outer, jn_inner and jn_side of Case 18. The subquery reads jn_side by jn_outer.g, which is not a
-- memo key, and finds no row for g 5 or 6.
select /*+ recompile parallel(0) USE_NL */ o.a, (select max(s.a) from jn_side s where s.k = o.g) mx from jn_outer o where not exists (select 1 from jn_inner i where i.k = o.k) and o.a <= 30 order by 1;
show trace;
select /*+ recompile parallel(0) */ o.a, (select max(s.a) from jn_side s where s.k = o.g) mx from jn_outer o where not exists (select /*+ NO_UNNEST */ 1 from jn_inner i where i.k = o.k) and o.a <= 30 order by 1;
select /*+ recompile parallel(0) USE_NL */ sum(mx), count(*) from (select o.a, (select max(s.a) from jn_side s where s.k = o.g) mx from jn_outer o where exists (select 1 from jn_inner i where i.k = o.k)) t;
select /*+ recompile parallel(0) */ sum(mx), count(*) from (select o.a, (select max(s.a) from jn_side s where s.k = o.g) mx from jn_outer o where exists (select /*+ NO_UNNEST */ 1 from jn_inner i where i.k = o.k)) t;


evaluate 'Case 25: NULL-safe equality as the correlation, NULL keys on both sides; result = NO_UNNEST';
-- Case 25 reads pk_outer of Case 22 (three NULL keys). jn_inner gets one row with a NULL key here.
insert into jn_inner values (900, null, 900);
select /*+ recompile parallel(0) USE_NL */ count(*), sum(o.a) from pk_outer o where exists (select 1 from jn_inner i where i.k <=> o.k);
show trace;
select /*+ recompile parallel(0) */ count(*), sum(o.a) from pk_outer o where exists (select /*+ NO_UNNEST */ 1 from jn_inner i where i.k <=> o.k);
select /*+ recompile parallel(0) USE_NL */ count(*), sum(o.a) from pk_outer o where not exists (select 1 from jn_inner i where i.k <=> o.k);
select /*+ recompile parallel(0) */ count(*), sum(o.a) from pk_outer o where not exists (select /*+ NO_UNNEST */ 1 from jn_inner i where i.k <=> o.k);
drop table pk_outer;
drop table jn_outer;
drop table jn_inner;
drop table jn_next;
drop table jn_side;


evaluate 'Case 26: anti inner whose outer rows all survive, 400 keys of 50 rows each under a 256K budget; one no-match entry per key keeps the MEMOIZE line';
-- sv_outer holds the keys 0 to 399 in insert order, 50 rows each, and sv_inner matches none of them.
-- One no-match entry per key takes about 58KB. A re-entry after a survive that recorded another no-match
-- would add an entry per outer row, fill the 256K budget within the first keys, and the misses of the
-- keys after that would give the memo up, so the MEMOIZE line would be gone (serial run, parallel(0)).
drop table if exists sv_outer;
drop table if exists sv_inner;
create table sv_outer (a int primary key, k int);
insert into sv_outer select rownum, (rownum - 1) / 50 from db_class a, db_class b, db_class c, db_class d limit 20000;
create table sv_inner (a int primary key, k int);
insert into sv_inner select rownum, rownum + 100000 from db_class a, db_class b limit 400;
create index i_sv_inner_k on sv_inner (k);
update statistics on all classes with fullscan;
set system parameters 'memoize_memory_limit=256K';
select /*+ recompile parallel(0) USE_NL */ count(*), sum(o.a) from sv_outer o where not exists (select 1 from sv_inner i where i.k = o.k);
show trace;
select /*+ recompile parallel(0) USE_NL */ count(*), sum(o.a) from sv_outer o where exists (select 1 from sv_inner i where i.k = o.k);
show trace;
set system parameters 'memoize_memory_limit=2M';
select /*+ recompile parallel(0) */ count(*), sum(o.a) from sv_outer o where not exists (select /*+ NO_UNNEST */ 1 from sv_inner i where i.k = o.k);
select /*+ recompile parallel(0) */ count(*), sum(o.a) from sv_outer o where exists (select /*+ NO_UNNEST */ 1 from sv_inner i where i.k = o.k);
drop table sv_outer;
drop table sv_inner;


evaluate 'Case 27: semi / anti inner whose probe keys hardly repeat; a 64K budget gives the memo up, a 4M budget keeps it; result = NO_UNNEST';
-- lo_outer: the first 5000 rows repeat the keys 0 to 9, the other 15000 rows have distinct keys, 15010 keys in all.
-- The statistics see keys that repeat, so the plan keeps the memo. With 64K the inserts stop early, the misses
-- of the distinct keys bring the hit ratio below one half, and the storage is released: no MEMOIZE line in a
-- serial run. With 4M every key is stored and the line stays. lo_inner holds each key below 10000 twice,
-- so the EXISTS stays a semi join.
drop table if exists lo_outer;
drop table if exists lo_inner;
create table lo_outer (a int primary key, k int);
insert into lo_outer select rownum, case when rownum <= 5000 then mod(rownum, 10) else rownum end from db_class a, db_class b, db_class c, db_class d limit 20000;
create table lo_inner (a int primary key, k int);
insert into lo_inner select rownum, mod(rownum, 10000) from db_class a, db_class b, db_class c limit 20000;
create index i_lo_inner_k on lo_inner (k);
update statistics on all classes with fullscan;
set system parameters 'memoize_memory_limit=64K';
select /*+ recompile parallel(0) USE_NL */ count(*), sum(o.a) from lo_outer o where exists (select 1 from lo_inner i where i.k = o.k);
show trace;
select /*+ recompile parallel(0) USE_NL */ count(*), sum(o.a) from lo_outer o where not exists (select 1 from lo_inner i where i.k = o.k);
show trace;
set system parameters 'memoize_memory_limit=4M';
select /*+ recompile parallel(0) USE_NL */ count(*), sum(o.a) from lo_outer o where exists (select 1 from lo_inner i where i.k = o.k);
show trace;
select /*+ recompile parallel(0) USE_NL */ count(*), sum(o.a) from lo_outer o where not exists (select 1 from lo_inner i where i.k = o.k);
show trace;
set system parameters 'memoize_memory_limit=2M';
select /*+ recompile parallel(0) */ count(*), sum(o.a) from lo_outer o where exists (select /*+ NO_UNNEST */ 1 from lo_inner i where i.k = o.k);
select /*+ recompile parallel(0) */ count(*), sum(o.a) from lo_outer o where not exists (select /*+ NO_UNNEST */ 1 from lo_inner i where i.k = o.k);
drop table lo_outer;
drop table lo_inner;


evaluate 'Case 28: class hierarchy (ALL superclass) as the semi / anti inner with keys only in the subclass, no memo for it; and a class hierarchy after a partitioned plain NL inner; result = NO_UNNEST = memoize off';
-- hs_sup holds the keys 0 to 2, its subclass hs_sub the keys 3 and 4. A semi / anti inner over a class hierarchy
-- gets no memo: its trace shows no MEMOIZE line, and its result must still match NO_UNNEST.
-- In the last two queries the scan of ALL ch_sup after the partitioned ch_pinner makes the chain block
-- iterator move ch_pinner from partition to partition, and its row memo is renewed for each block.
drop class if exists hs_sub;
drop class if exists hs_sup;
drop table if exists hs_outer;
drop class if exists ch_sub;
drop class if exists ch_sup;
drop table if exists ch_pinner;
create table hs_outer (a int primary key, k int);
insert into hs_outer select rownum, mod(rownum, 6) from db_class a, db_class b, db_class c limit 300;
create class hs_sup (k int, v int);
create class hs_sub under hs_sup (w int);
insert into hs_sup select mod(rownum, 3), rownum from db_class a limit 6;
insert into hs_sub (k, v, w) select 3 + mod(rownum, 2), rownum, 1 from db_class a limit 4;
create index i_hs_sup_k on hs_sup (k);
create class ch_sup (k int, v int);
create class ch_sub under ch_sup (w int);
insert into ch_sup select mod(rownum, 5), rownum from db_class a limit 10;
insert into ch_sub (k, v, w) select mod(rownum, 5), rownum + 100, 1 from db_class a limit 10;
create index i_ch_sup_k on ch_sup (k);
create table ch_pinner (k int, v int) partition by hash (v) partitions 3;
insert into ch_pinner select mod(rownum, 5), rownum from db_class a limit 15;
create index i_ch_pinner_k on ch_pinner (k);
update statistics on all classes with fullscan;
select /*+ recompile parallel(0) USE_NL */ count(*), min(o.k), max(o.k) from hs_outer o where exists (select 1 from all hs_sup s where s.k = o.k);
show trace;
select /*+ recompile parallel(0) */ count(*), min(o.k), max(o.k) from hs_outer o where exists (select /*+ NO_UNNEST */ 1 from all hs_sup s where s.k = o.k);
select /*+ recompile parallel(0) USE_NL */ count(*), min(o.k), max(o.k) from hs_outer o where not exists (select 1 from all hs_sup s where s.k = o.k);
select /*+ recompile parallel(0) */ count(*), min(o.k), max(o.k) from hs_outer o where not exists (select /*+ NO_UNNEST */ 1 from all hs_sup s where s.k = o.k);
select /*+ recompile ordered use_nl parallel(0) */ count(*), sum(p.v), sum(s.v) from hs_outer o, ch_pinner p, all ch_sup s where p.k = o.k and s.k = p.k;
show trace;
set system parameters 'memoize_memory_limit=0';
select /*+ recompile ordered use_nl parallel(0) */ count(*), sum(p.v), sum(s.v) from hs_outer o, ch_pinner p, all ch_sup s where p.k = o.k and s.k = p.k;
set system parameters 'memoize_memory_limit=2M';
drop class hs_sub;
drop class hs_sup;
drop table hs_outer;
drop class ch_sub;
drop class ch_sup;
drop table ch_pinner;


evaluate 'Case 29: two unnested subqueries in one query, a semi or anti inner followed by an anti inner, and an anti inner followed by a partitioned table join; every inner memoized; result = NO_UNNEST';
-- c2_outer has k 0 to 4 and j 0 to 6. c2_ia has no k 4, c2_ib has only j 0 to 2, c2_pnext is hash partitioned
-- and is joined on k after the anti inner, so a surviving outer row walks its partitions.
drop table if exists c2_outer;
drop table if exists c2_ia;
drop table if exists c2_ib;
drop table if exists c2_pnext;
create table c2_outer (a int primary key, k int, j int);
insert into c2_outer select rownum, mod(rownum, 5), mod(rownum, 7) from db_class a, db_class b, db_class c limit 300;
create table c2_ia (a int primary key, k int);
insert into c2_ia select rownum, mod(rownum, 5) from db_class a, db_class b limit 40;
delete from c2_ia where k = 4;
create index i_c2_ia_k on c2_ia (k);
create table c2_ib (a int primary key, j int);
insert into c2_ib select rownum, mod(rownum, 3) from db_class a, db_class b limit 30;
create index i_c2_ib_j on c2_ib (j);
create table c2_pnext (a int primary key, k int) partition by hash (a) partitions 3;
insert into c2_pnext select rownum, mod(rownum, 5) from db_class a, db_class b limit 30;
create index i_c2_pnext_k on c2_pnext (k);
update statistics on all classes with fullscan;
select /*+ recompile parallel(0) USE_NL */ count(*), sum(a) from c2_outer o where exists (select 1 from c2_ia ia where ia.k = o.k) and not exists (select 1 from c2_ib ib where ib.j = o.j);
show trace;
select /*+ recompile parallel(0) */ count(*), sum(a) from c2_outer o where exists (select /*+ NO_UNNEST */ 1 from c2_ia ia where ia.k = o.k) and not exists (select /*+ NO_UNNEST */ 1 from c2_ib ib where ib.j = o.j);
select /*+ recompile parallel(0) USE_NL */ count(*), sum(a) from c2_outer o where not exists (select 1 from c2_ia ia where ia.k = o.k) and not exists (select 1 from c2_ib ib where ib.j = o.j);
show trace;
select /*+ recompile parallel(0) */ count(*), sum(a) from c2_outer o where not exists (select /*+ NO_UNNEST */ 1 from c2_ia ia where ia.k = o.k) and not exists (select /*+ NO_UNNEST */ 1 from c2_ib ib where ib.j = o.j);
select /*+ recompile parallel(0) ordered use_nl */ count(*), sum(p.a) from c2_outer o, c2_pnext p where p.k = mod(o.k + 1, 5) and not exists (select 1 from c2_ia ia where ia.k = o.k);
show trace;
select /*+ recompile parallel(0) */ count(*), sum(p.a) from c2_outer o, c2_pnext p where p.k = mod(o.k + 1, 5) and not exists (select /*+ NO_UNNEST */ 1 from c2_ia ia where ia.k = o.k);


evaluate 'Case 30: one prepared statement executed again with other host variable values; result = the same query with the values as literals and NO_UNNEST';
-- Case 30 reads c2_outer and c2_ia of Case 29. The second value bounds c2_ia.a and is not a memo key, so
-- every execution needs its own memo. The first values come back last to check that nothing is left over.
prepare q_anti from 'select count(*), sum(o.a) from c2_outer o where o.a <= ? and not exists (select 1 from c2_ia ia where ia.k = o.k and ia.a > ?)';
execute q_anti using 300, 0;
execute q_anti using 300, 37;
execute q_anti using 100, 37;
execute q_anti using 300, 0;
show trace;
deallocate prepare q_anti;
select /*+ recompile parallel(0) */ count(*), sum(o.a) from c2_outer o where o.a <= 300 and not exists (select /*+ NO_UNNEST */ 1 from c2_ia ia where ia.k = o.k and ia.a > 0);
select /*+ recompile parallel(0) */ count(*), sum(o.a) from c2_outer o where o.a <= 300 and not exists (select /*+ NO_UNNEST */ 1 from c2_ia ia where ia.k = o.k and ia.a > 37);
select /*+ recompile parallel(0) */ count(*), sum(o.a) from c2_outer o where o.a <= 100 and not exists (select /*+ NO_UNNEST */ 1 from c2_ia ia where ia.k = o.k and ia.a > 37);
drop table c2_outer;
drop table c2_ia;
drop table c2_ib;
drop table c2_pnext;


evaluate 'Case 31: outer table scanned in parallel; the workers memoize the semi / anti inner; result = NO_UNNEST';
-- no parallel(0) hint: subquery_big has 20000 rows in about 70 heap pages, past the parallel heap scan threshold
-- of 32 pages under CTP, so its scan runs in parallel. col1 > 4993 leaves a match for col2 'C' only.
select /*+ recompile USE_NL */ count(*), sum(a.col5) from subquery_big a where exists (select 1 from subquery_small where col2=a.col4 and col1 > 4993);
show trace;
select /*+ recompile USE_NL */ count(*), sum(a.col5) from subquery_big a where not exists (select 1 from subquery_small where col2=a.col4 and col1 > 4993);
show trace;
select /*+ recompile parallel(0) */ count(*), sum(a.col5) from subquery_big a where exists (select /*+ NO_UNNEST */ 1 from subquery_small where col2=a.col4 and col1 > 4993);
select /*+ recompile parallel(0) */ count(*), sum(a.col5) from subquery_big a where not exists (select /*+ NO_UNNEST */ 1 from subquery_small where col2=a.col4 and col1 > 4993);


evaluate 'Case 32: SELECT ... FOR UPDATE locks only the outer table; the semi inner is still memoized, result = NO_UNNEST';
-- FOR UPDATE without OF locks the outer table only: the memo is withheld only from a scan that locks its rows
select /*+ recompile parallel(0) USE_NL */ a.col5 from subquery_big a where exists (select 1 from subquery_small where col2=a.col4) and a.col5 <= 5 order by 1 for update;
show trace;
select /*+ recompile parallel(0) */ a.col5 from subquery_big a where exists (select /*+ NO_UNNEST */ 1 from subquery_small where col2=a.col4) and a.col5 <= 5 order by 1 for update;
show trace;
-- the last traced query is read by show trace above, so turning trace off leaves no plan in the session
set trace off;


set system parameters 'memoize_memory_limit=default';

drop table subquery_big;
drop table subquery_small;
