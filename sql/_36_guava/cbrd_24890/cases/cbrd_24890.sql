/**
 *  This test case verifies CBRD-24890: min(), max() functions not being optimized for index scans in specific cases
 *
 *  When the index gives the column of MIN and MAX in order, the engine reads the range from its ends and stops at the
 *  first key that qualifies. The trace marks such a scan with min_max_only: true. Each optimized query is followed by
 *  the same query on an expression of the column, such as colb + 0, which that scan cannot read, so both must return
 *  the same values.
 *  CBRD-27058 (NULL keys in the index) and CBRD-28116 (correlated subquery and HAVING) changed this scan later.
 *
 *  Coverage:
 *    Case 1:  MIN and MAX optimized, index cola DESC, colb ASC
 *    Case 2:  MAX and MIN optimized, index cola ASC, colb ASC
 *    Case 3:  MIN and MAX optimized, index cola DESC, colb DESC
 *    Case 4:  MAX and MIN optimized, index cola DESC, colb ASC
 *    Case 5:  MIN and MAX optimized, index cola ASC, colb DESC
 *    Case 6:  MIN optimized with a range condition on colb, no index hint
 *    Case 7:  MAX optimized with a range condition on colb, no index hint
 *    Case 8:  MIN optimized with a range condition on colb, index cola DESC, colb ASC
 *    Case 9:  MAX optimized with a range condition on colb, index cola DESC, colb DESC
 *    Case 10: not optimized with a range condition on cola
 *    Case 11: not optimized with an expression on colb
 *    Case 12: not optimized without a condition on cola
 *    Case 13: MIN optimized in a correlated subquery
 *    Case 14: MAX optimized in a correlated subquery
 *    Case 15: MIN optimized in a correlated subquery with a filter on a column outside the index
 *    Case 16: not optimized on a partitioned table
 *    Case 17: not optimized when MIN is mixed with SUM
 *    Case 18: not optimized with GROUP BY
 *    Case 19: optimized when HAVING has only MIN of the same column
 *    Case 20: not optimized when HAVING has COUNT
 *    Case 21: MIN and MAX return NULL when no key matches
 *    Case 22: optimized MIN and MAX ignore NULL keys (CBRD-27058), ascending and descending colb
 *    Case 23: MIN and MAX return NULL when every key is NULL
 *    Case 24: MIN mixed with SUM ignores NULL keys (CBRD-27058)
 *    Case 25: MIN and MAX optimized with a filter on a column outside the index that the end keys do not pass
 *    Case 26: not optimized with only a filter on a column outside the index
 *    Case 27: MIN and MAX optimized on VARCHAR and DATE columns
 *    Case 28: MIN and MAX optimized with bounds that are equal to a key, inclusive and exclusive
 *    Case 29: not optimized on an ENUM column
 *    Case 30: not optimized with MIN of two different columns, one of which has NULL keys
 */

drop table if exists minmax_tbl;

create table minmax_tbl (
  cola int,
  colb int,
  colc varchar(100)
);

insert into minmax_tbl
select
  mod(rownum - 1, 20) + 1 as cola,
  (rownum - 1) * 10 + 100 as colb,
  concat('v', rownum)
from db_class a, db_class b
where rownum <= 500;

-- Index combinations
create index idx_cola_colb_asc_asc on minmax_tbl(cola asc, colb asc);
create index idx_cola_colb_asc_desc on minmax_tbl(cola asc, colb desc);
create index idx_cola_colb_desc_asc on minmax_tbl(cola desc, colb asc);
create index idx_cola_colb_desc_desc on minmax_tbl(cola desc, colb desc);

-- show trace prints the query plan only for a query compiled while the trace is on, so the traced queries have the recompile hint
set trace on;

-- ============================================================================
-- Optimizable MIN/MAX queries with different index sort directions
-- ============================================================================

evaluate 'Case 1: MIN and MAX optimized, index cola DESC, colb ASC';
select /*+ recompile */ min(colb), max(colb)
  from minmax_tbl FORCE INDEX (idx_cola_colb_desc_asc)
 where cola = 1;
show trace;
-- the trace of this one shows that the query on the expression does not use the scan; the later ones have no trace
select /*+ recompile */ min(colb + 0), max(colb + 0)
  from minmax_tbl FORCE INDEX (idx_cola_colb_desc_asc)
 where cola = 1;
show trace;

evaluate 'Case 2: MAX and MIN optimized, index cola ASC, colb ASC';
select /*+ recompile */ max(colb), min(colb)
  from minmax_tbl FORCE INDEX (idx_cola_colb_asc_asc)
 where cola = 1;
show trace;
select max(colb + 0), min(colb + 0)
  from minmax_tbl FORCE INDEX (idx_cola_colb_asc_asc)
 where cola = 1;

evaluate 'Case 3: MIN and MAX optimized, index cola DESC, colb DESC';
select /*+ recompile */ min(colb), max(colb)
  from minmax_tbl FORCE INDEX (idx_cola_colb_desc_desc)
 where cola = 1;
show trace;
select min(colb + 0), max(colb + 0)
  from minmax_tbl FORCE INDEX (idx_cola_colb_desc_desc)
 where cola = 1;

-- unlike Case 1, MAX comes first in the select list
evaluate 'Case 4: MAX and MIN optimized, index cola DESC, colb ASC';
select /*+ recompile */ max(colb), min(colb)
  from minmax_tbl FORCE INDEX (idx_cola_colb_desc_asc)
 where cola = 1;
show trace;
select max(colb + 0), min(colb + 0)
  from minmax_tbl FORCE INDEX (idx_cola_colb_desc_asc)
 where cola = 1;

evaluate 'Case 5: MIN and MAX optimized, index cola ASC, colb DESC';
select /*+ recompile */ min(colb), max(colb)
  from minmax_tbl FORCE INDEX (idx_cola_colb_asc_desc)
 where cola = 1;
show trace;
select min(colb + 0), max(colb + 0)
  from minmax_tbl FORCE INDEX (idx_cola_colb_asc_desc)
 where cola = 1;

-- ============================================================================
-- Range filter cases
-- ============================================================================

-- Cases 6 and 7 have no index hint: they also show which index the optimizer picks
evaluate 'Case 6: MIN optimized with a range condition on colb, no index hint';
select /*+ recompile */ min(colb)
  from minmax_tbl
 where cola = 1
   and colb > 200;
show trace;
select min(colb + 0)
  from minmax_tbl
 where cola = 1
   and colb > 200;

evaluate 'Case 7: MAX optimized with a range condition on colb, no index hint';
select /*+ recompile */ max(colb)
  from minmax_tbl
 where cola = 1
   and colb < 500;
show trace;
select max(colb + 0)
  from minmax_tbl
 where cola = 1
   and colb < 500;

evaluate 'Case 8: MIN optimized with a range condition on colb, index cola DESC, colb ASC';
select /*+ recompile */ min(colb)
  from minmax_tbl FORCE INDEX (idx_cola_colb_desc_asc)
 where cola = 1
   and colb > 200;
show trace;
select min(colb + 0)
  from minmax_tbl FORCE INDEX (idx_cola_colb_desc_asc)
 where cola = 1
   and colb > 200;

evaluate 'Case 9: MAX optimized with a range condition on colb, index cola DESC, colb DESC';
select /*+ recompile */ max(colb)
  from minmax_tbl FORCE INDEX (idx_cola_colb_desc_desc)
 where cola = 1
   and colb < 500;
show trace;
select max(colb + 0)
  from minmax_tbl FORCE INDEX (idx_cola_colb_desc_desc)
 where cola = 1
   and colb < 500;

-- ============================================================================
-- Not optimizable: colb is not in order, or MIN/MAX is not on the column itself
-- ============================================================================

-- in this index neither end of the range has the smallest colb, so a scan that stopped there would return another value
evaluate 'Case 10: not optimized with a range condition on cola';
select /*+ recompile */ min(colb)
  from minmax_tbl FORCE INDEX (idx_cola_colb_desc_asc)
 where cola > 1;
show trace;

evaluate 'Case 11: not optimized with an expression on colb';
select /*+ recompile */ min(colb), max(-colb)
  from minmax_tbl FORCE INDEX (idx_cola_colb_desc_asc)
 where cola = 1;
show trace;

evaluate 'Case 12: not optimized without a condition on cola';
select /*+ recompile */ min(colb)
  from minmax_tbl;
show trace;

-- ============================================================================
-- Correlated subquery MIN/MAX optimization cases
-- ============================================================================

evaluate 'Case 13: MIN optimized in a correlated subquery';
select /*+ recompile */
       (select min(colb)
          from minmax_tbl
         where cola = a.cola)
  from minmax_tbl a
 order by a.cola, a.colb
 limit 1;
show trace;
select (select min(colb + 0)
          from minmax_tbl
         where cola = a.cola)
  from minmax_tbl a
 order by a.cola, a.colb
 limit 1;

evaluate 'Case 14: MAX optimized in a correlated subquery';
select /*+ recompile */
       (select max(colb)
          from minmax_tbl
         where cola = a.cola)
  from minmax_tbl a
 order by a.cola, a.colb
 limit 1;
show trace;
select (select max(colb + 0)
          from minmax_tbl
         where cola = a.cola)
  from minmax_tbl a
 order by a.cola, a.colb
 limit 1;

evaluate 'Case 15: MIN optimized in a correlated subquery with a filter on a column outside the index';
select /*+ recompile */
       (select min(colb)
          from minmax_tbl
         where cola = a.cola
           and colc like 'v1%')
  from minmax_tbl a
 order by a.cola, a.colb
 limit 1;
show trace;
select (select min(colb + 0)
          from minmax_tbl
         where cola = a.cola
           and colc like 'v1%')
  from minmax_tbl a
 order by a.cola, a.colb
 limit 1;

set trace off;

-- ============================================================================
-- Not optimizable: partition
-- ============================================================================

drop table if exists minmax_part;

create table minmax_part (
  cola int,
  colb int,
  colc varchar(100)
)
partition by range (colb) (
  partition pa values less than (1300),
  partition pb values less than (2500),
  partition pc values less than (3700),
  partition pd values less than maxvalue
);

insert into minmax_part
select
  mod(rownum - 1, 20) + 1 as cola,
  (rownum - 1) * 10 + 100 as colb,
  concat('v', rownum)
from db_class a, db_class b
where rownum <= 500;

create index idx_part_cola_colb_asc on minmax_part(cola asc, colb asc);
create index idx_part_cola_colb_desc on minmax_part(cola desc, colb desc);

set trace on;

-- every partition has rows of cola = 1, so a scan that stopped in one partition would return another MIN or MAX
evaluate 'Case 16: not optimized on a partitioned table';
select /*+ recompile */ min(colb), max(colb)
  from minmax_part
 where cola = 1;
show trace;

-- ============================================================================
-- Not optimizable: MIN/MAX mixed with other aggregates, or GROUP BY
-- ============================================================================

evaluate 'Case 17: not optimized when MIN is mixed with SUM';
select /*+ recompile */ min(colb), sum(colb)
  from minmax_tbl FORCE INDEX (idx_cola_colb_asc_asc)
 where cola = 1;
show trace;

evaluate 'Case 18: not optimized with GROUP BY';
select /*+ recompile */ cola, min(colb)
  from minmax_tbl FORCE INDEX (idx_cola_colb_asc_asc)
 where cola in (1, 2)
 group by cola
 order by cola;
show trace;

-- ============================================================================
-- HAVING cases
-- ============================================================================

evaluate 'Case 19: optimized when HAVING has only MIN of the same column';
select /*+ recompile */ min(colb)
  from minmax_tbl FORCE INDEX (idx_cola_colb_asc_asc)
 where cola = 1
having min(colb) > 0;
show trace;
select min(colb + 0)
  from minmax_tbl FORCE INDEX (idx_cola_colb_asc_asc)
 where cola = 1
having min(colb + 0) > 0;

evaluate 'Case 20: not optimized when HAVING has COUNT';
select /*+ recompile */ min(colb)
  from minmax_tbl FORCE INDEX (idx_cola_colb_asc_asc)
 where cola = 1
having count(*) > 0;
show trace;

-- ============================================================================
-- MIN/MAX queries with NULL results and NULL values
-- ============================================================================

-- Cases 21 and 23 have the plan of Case 22, but the trace marks the scan only when it found a row for each aggregate
evaluate 'Case 21: MIN and MAX return NULL when no key matches';
select /*+ recompile */ min(colb), max(colb)
  from minmax_tbl FORCE INDEX (idx_cola_colb_asc_asc)
 where cola = 999;
show trace;

-- Cases 22 to 24 and Case 30 read these rows: cola 30 has only NULL in colb, cola 31 has NULL and one value
insert into minmax_tbl values (30, null, 'null_only_1');
insert into minmax_tbl values (30, null, 'null_only_2');
insert into minmax_tbl values (31, null, 'mix_null_1');
insert into minmax_tbl values (31, -5, 'mix_val');
insert into minmax_tbl values (31, null, 'mix_null_2');

evaluate 'Case 22: optimized MIN and MAX ignore NULL keys (CBRD-27058), ascending and descending colb';
select /*+ recompile */ min(colb), max(colb)
  from minmax_tbl FORCE INDEX (idx_cola_colb_asc_asc)
 where cola = 31;
show trace;
select min(colb + 0), max(colb + 0)
  from minmax_tbl FORCE INDEX (idx_cola_colb_asc_asc)
 where cola = 31;
select /*+ recompile */ min(colb), max(colb)
  from minmax_tbl FORCE INDEX (idx_cola_colb_asc_desc)
 where cola = 31;
show trace;
select min(colb + 0), max(colb + 0)
  from minmax_tbl FORCE INDEX (idx_cola_colb_asc_desc)
 where cola = 31;

evaluate 'Case 23: MIN and MAX return NULL when every key is NULL';
select /*+ recompile */ min(colb), max(colb)
  from minmax_tbl FORCE INDEX (idx_cola_colb_asc_asc)
 where cola = 30;
show trace;

evaluate 'Case 24: MIN mixed with SUM ignores NULL keys (CBRD-27058)';
select /*+ recompile */ min(colb), sum(colb)
  from minmax_tbl FORCE INDEX (idx_cola_colb_asc_asc)
 where cola = 31;
show trace;

-- ============================================================================
-- Filter on a column outside the index
-- ============================================================================

-- unlike Case 15, the first and the last key of cola = 1 do not pass the filter, so the scan has to go on to the next keys
evaluate 'Case 25: MIN and MAX optimized with a filter on a column outside the index that the end keys do not pass';
select /*+ recompile */ min(colb), max(colb)
  from minmax_tbl FORCE INDEX (idx_cola_colb_asc_asc)
 where cola = 1
   and colc like 'v2%';
show trace;
select min(colb + 0), max(colb + 0)
  from minmax_tbl FORCE INDEX (idx_cola_colb_asc_asc)
 where cola = 1
   and colc like 'v2%';

evaluate 'Case 26: not optimized with only a filter on a column outside the index';
select /*+ recompile */ min(colb)
  from minmax_tbl
 where colc like 'v1%';
show trace;

-- ============================================================================
-- Other types of the MIN/MAX column
-- ============================================================================

set trace off;

drop table if exists minmax_type;

create table minmax_type (
  cola int,
  cols varchar(10),
  cold date,
  cole enum('small', 'medium', 'large')
);

insert into minmax_type values
  (1, 'banana', date'2025-03-01', 'medium'),
  (1, 'apple', date'2025-07-31', 'large'),
  (1, null, null, null),
  (1, 'cherry', date'2024-12-31', 'small'),
  (2, 'aaa', date'2020-01-01', 'small'),
  (2, 'zzz', date'2030-01-01', 'large');

create index idx_cola_cols on minmax_type(cola, cols);
create index idx_cola_cold on minmax_type(cola, cold);
create index idx_cola_cole on minmax_type(cola, cole);

set trace on;

evaluate 'Case 27: MIN and MAX optimized on VARCHAR and DATE columns';
select /*+ recompile */ min(cols), max(cols)
  from minmax_type FORCE INDEX (idx_cola_cols)
 where cola = 1;
show trace;
select min(concat(cols, '')), max(concat(cols, ''))
  from minmax_type FORCE INDEX (idx_cola_cols)
 where cola = 1;
select /*+ recompile */ min(cold), max(cold)
  from minmax_type FORCE INDEX (idx_cola_cold)
 where cola = 1;
show trace;
select min(cold + 0), max(cold + 0)
  from minmax_type FORCE INDEX (idx_cola_cold)
 where cola = 1;

-- unlike Cases 6 and 8, each bound is a value that colb has for cola = 1, and each query has both bounds
evaluate 'Case 28: MIN and MAX optimized with bounds that are equal to a key, inclusive and exclusive';
select /*+ recompile */ min(colb), max(colb)
  from minmax_tbl FORCE INDEX (idx_cola_colb_asc_asc)
 where cola = 1
   and colb >= 500 and colb <= 1500;
show trace;
select min(colb + 0), max(colb + 0)
  from minmax_tbl FORCE INDEX (idx_cola_colb_asc_asc)
 where cola = 1
   and colb >= 500 and colb <= 1500;
select /*+ recompile */ min(colb), max(colb)
  from minmax_tbl FORCE INDEX (idx_cola_colb_desc_desc)
 where cola = 1
   and colb > 500 and colb < 1500;
show trace;
select min(colb + 0), max(colb + 0)
  from minmax_tbl FORCE INDEX (idx_cola_colb_desc_desc)
 where cola = 1
   and colb > 500 and colb < 1500;

evaluate 'Case 29: not optimized on an ENUM column';
select /*+ recompile */ min(cole), max(cole)
  from minmax_type FORCE INDEX (idx_cola_cole)
 where cola = 1;
show trace;

-- cola 31 has rows with NULL in colb: a filter that removes them for MIN(colb) would change MIN(colc)
evaluate 'Case 30: not optimized with MIN of two different columns, one of which has NULL keys';
select /*+ recompile */ min(colb), min(colc)
  from minmax_tbl FORCE INDEX (idx_cola_colb_asc_asc)
 where cola = 31;
show trace;

set trace off;

drop table minmax_tbl;
drop table minmax_part;
drop table minmax_type;
