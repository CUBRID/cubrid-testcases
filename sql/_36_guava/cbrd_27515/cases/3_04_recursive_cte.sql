/**
 *  This test case verifies CBRD-27515: a hash join writes the columns and expressions of the node above it,
 *  and that node passes the hash join's list file through instead of reading it again.
 *  AC-3.2 to AC-3.4 and AC-4: statements around a hash join result, and the trace.
 *  TC-3-04: the recursive part of a recursive CTE uses a hash join.
 *
 *  Every sub-case compares its result rows with the answer. Consecutive sub-cases that read ta, tb, tc and
 *  td unchanged share one copy of them. A sub-case that needs other tables or other rows makes its own,
 *  named from ta, and drops them afterwards.
 *
 *  Every sub-case is followed by a query that counts, in the trace of the sub-case, the SCAN (temp ...)
 *  lines (temp_scans) and the HASH BUILD # lines (hash_builds). Since CBRD-28345 a streaming hash join
 *  hands its rows on without writing a list file, so temp_scans counts only the list files written by
 *  other nodes and hash_builds confirms the hash join ran. CTP masks the digits of a trace, so the
 *  counts are read as a result row.
 *
 *  A sub-case marked "trace" also shows its trace: the node tree is the same as without the change.
 *
 *  Sub-cases:
 *    Sub-case     Case
 *    TC-3-04-01   hash join in the recursive part
 */

set trace on;


-- =====================================================================================================================
-- TC-3-04: the recursive part of a recursive CTE uses a hash join
-- =====================================================================================================================

-- ---------------------------------------------------------------------------------------------------------------------
-- TC-3-04-01: hash join in the recursive part
--
--   The hash join in the recursive part streams without a temp list, while the other scans read the CTE result.
-- ---------------------------------------------------------------------------------------------------------------------
evaluate 'TC-3-04-01: hash join in the recursive part';

-- the tables of TC-3-04-01
drop table if exists ta, tb, tc, td;
create table ta (ca int, cb int);
create table tb (ca int, cb int);
create table tc (ca int, cb int);
create table td (ca int, cb int);
insert into ta values (1, 11), (1, 11), (2, 20);
insert into tb values (1, 101), (1, 101), (3, 30);
insert into tc values (1, 1001), (4, 40);
insert into td values (1, 7), (5, 50);
update statistics on ta, tb, tc, td with fullscan;

with recursive r (n) as (select 1 from db_root union all select /*+ recompile use_hash parallel(4) */ r.n + 1 from r, ta a where r.n < 3 and a.ca = r.n) select n from r;
select regexp_count (trace_stats (), 'SCAN \(temp') as temp_scans, regexp_count (trace_stats (), 'HASH BUILD #[0-9]') as hash_builds from db_root;

drop table if exists ta, tb, tc, td;


set trace off;
