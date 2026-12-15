/**
 *  This test case verifies CBRD-27251: trailing-space stripping disagrees between the histogram
 *  sampler and the client-side probe for CHAR and VARCHAR keys.
 *
 *  Before the fix the sampler stripped trailing spaces from a stored value when the COLUMN was
 *  CHAR, while the planner stripped them from a probe constant when the CONSTANT was CHAR. A
 *  string literal is CHAR and is not coerced to VARCHAR, so the probe "abcd " against a VARCHAR
 *  column was stripped to "abcd" and took the frequency of the "abcd" value, although under the
 *  default ignore_trailing_space=no the executor treats "abcd" and "abcd " as different values.
 *  On a CHAR column the executor runs LIKE and REGEXP on the value padded to the column width,
 *  while the histogram matched the pattern against the stripped value, so a pattern that needs
 *  the padding matched almost nothing.
 *  The fix strips by the column type on both sides and re-pads stored CHAR values to the column
 *  width, which the histogram now records, before LIKE and REGEXP are estimated.
 *
 *  CTP masks the numbers of a plan, so each case checks a plan choice that depends on the
 *  estimate. t_vcs has 10,000 rows (6,000 of "abcd", 20 of "abcd " with one space, 20 of
 *  "abcd" with four spaces, 3,960 fillers) and an index on c. An equality estimated at 20 rows
 *  takes the index scan, one estimated at 6,000 rows the sequential scan. count(pad) keeps the
 *  index from covering the query. t_chs has 10,000 rows of CHAR(8), 6,000 of them "abcd", and is
 *  joined on k to t_ref, filtered to 1,000 rows by r.g = 1. When the estimate of the pattern
 *  on t_chs is above those 1,000 rows, t_ref is the outer table, and when it is a few rows,
 *  t_chs is. Both tables fit the 10,000-row reservoir, so WITH FULLSCAN gives an exact histogram.
 *  Each query has the recompile hint: auto-parameterization gives the queries of one shape one
 *  plan cache key.
 *
 *  Coverage:
 *    Case 1:  VARCHAR, equality with "abcd " (one space), 20 rows - index scan
 *    Case 2:  VARCHAR, equality with "abcd" and four spaces, 20 rows - index scan
 *    Case 3:  controls - equality with "abcd", 6,000 rows, sequential scan, and with a filler, index scan
 *    Case 4:  CHAR, LIKE with "abcd", a space and a percent sign, 6,000 rows - t_ref is the outer table
 *    Case 5:  CHAR, LIKE with "abcd" and four spaces and no wildcard, 6,000 rows - t_ref is the outer table
 *    Case 6:  CHAR, REGEXP that needs one or more spaces after "abcd", 6,000 rows - t_ref is the outer table
 *    Case 7:  controls - CHAR equality with "abcd" and LIKE with "abcd" and a percent sign, 6,000 rows,
 *             t_ref is the outer table, and an equality with a filler, 1 row, t_chs is the outer table
 */

drop table if exists t_vcs, t_chs, t_ref;

-- 10,000 rows of about 110 bytes, about 70 heap pages
create table t_vcs (c varchar(32), pad varchar(100));
insert into t_vcs select 'abcd', lpad ('x', 100, 'x') from db_root connect by level <= 6000;
insert into t_vcs select 'abcd ', lpad ('x', 100, 'x') from db_root connect by level <= 20;
insert into t_vcs select 'abcd    ', lpad ('x', 100, 'x') from db_root connect by level <= 20;
insert into t_vcs select 'f' || level, lpad ('x', 100, 'x') from db_root connect by level <= 3960;
create index i_vcs_c on t_vcs (c);

-- CHAR(8) pads each value to 8 characters, k 1 to 6000 hold abcd, k 6001 to 10000 the fillers
create table t_chs (k int, c char(8), pad varchar(100));
insert into t_chs select level, 'abcd', lpad ('x', 100, 'x') from db_root connect by level <= 6000;
insert into t_chs select 6000 + level, 'f' || level, lpad ('x', 100, 'x') from db_root connect by level <= 4000;
create index i_chs_k on t_chs (k);

create table t_ref (k int, g int, pad varchar(100));
insert into t_ref select level, mod (level, 10), lpad ('y', 100, 'y') from db_root connect by level <= 10000;
create index i_ref_k on t_ref (k);
create index i_ref_g on t_ref (g);

update statistics on t_vcs, t_chs, t_ref with fullscan;

-- the values as stored: VARCHAR keeps its trailing spaces, CHAR(8) is padded to 8 characters
select c, length (c), count (*) from t_vcs where c < 'b' group by c order by c;
select c, length (c), count (*) from t_chs where k <= 6000 group by c order by c;

evaluate 'Case 1: VARCHAR equality with abcd and one trailing space matches 20 rows; result = iscan i_vcs_c';
--@queryplan
select /*+ recompile */ count (pad) from t_vcs where c = 'abcd ';

evaluate 'Case 2: VARCHAR equality with abcd and four trailing spaces matches 20 rows; result = iscan i_vcs_c';
--@queryplan
select /*+ recompile */ count (pad) from t_vcs where c = 'abcd    ';

evaluate 'Case 3: controls, equality with abcd matches 6000 rows - sscan, with a filler 1 row - iscan i_vcs_c';
--@queryplan
select /*+ recompile */ count (pad) from t_vcs where c = 'abcd';
--@queryplan
select /*+ recompile */ count (pad) from t_vcs where c = 'f17';

evaluate 'Case 4: CHAR LIKE with abcd, a space and a percent sign matches the padded 6000 rows; result = t_ref outer';
--@queryplan
select /*+ recompile */ count (*), sum (h.k) from t_chs h, t_ref r where h.k = r.k and r.g = 1 and h.c like 'abcd %';

evaluate 'Case 5: CHAR LIKE with abcd and four spaces, no wildcard, matches the padded 6000 rows; result = t_ref outer';
--@queryplan
select /*+ recompile */ count (*), sum (h.k) from t_chs h, t_ref r where h.k = r.k and r.g = 1 and h.c like 'abcd    ';

evaluate 'Case 6: CHAR REGEXP that needs spaces after abcd matches the padded 6000 rows; result = t_ref outer';
--@queryplan
select /*+ recompile */ count (*), sum (h.k) from t_chs h, t_ref r where h.k = r.k and r.g = 1 and h.c regexp '^abcd +$';

evaluate 'Case 7: controls, CHAR equality and LIKE with abcd and a percent sign - t_ref outer, a filler - t_chs outer';
--@queryplan
select /*+ recompile */ count (*), sum (h.k) from t_chs h, t_ref r where h.k = r.k and r.g = 1 and h.c = 'abcd';
--@queryplan
select /*+ recompile */ count (*), sum (h.k) from t_chs h, t_ref r where h.k = r.k and r.g = 1 and h.c like 'abcd%';
--@queryplan
select /*+ recompile */ count (*), sum (h.k) from t_chs h, t_ref r where h.k = r.k and r.g = 1 and h.c = 'f1';

drop table t_vcs, t_chs, t_ref;
