/**
 *  This test case verifies CBRD-27989: A selected ROWNUM takes the last row number on every row
 *  when an earlier analytic evaluation skips its sort by the index order
 *
 *  The index on column a lets the first analytic evaluation group (over (order by a)) skip its
 *  sort, and a later group (over (order by b, a)) still sorts. Before the fix the sorting group
 *  evaluated the selected ROWNUM (INST_NUM ()) too early, so every row got the last row number.
 *  After the fix ROWNUM follows the output row order. No query has an ORDER BY on purpose,
 *  because the output order is what ROWNUM numbers, and in Case 7, Case 8, Case 11 and Case 12
 *  what the ROWNUM range cuts: the sort keys of every sorting group are unique, so that order is
 *  fixed. For this reason Case 1 and Case 2 are the two reproduction queries of the issue with a
 *  added to the sort key of the sorting group: the issue sorts by b alone, 4 rows share each
 *  value of b, and the query does not fix their order, so it does not fix which ROWNUM each of
 *  them takes either. Case 2 also sorts b descending.
 *  Case 11 and Case 12 keep a ROWNUM range in WHERE and select no ROWNUM: LEAD, LAG, NTILE,
 *  FIRST_VALUE and LAST_VALUE of the sorting group must still be computed from all rows.
 *  Case 13 and Case 14 print the trace of a case above, to show which path that case takes.
 *
 *  Coverage:
 *    Case 1:  SUM in the sorting group, the first reproduction query of the issue with a added to the sort key: ROWNUM is 1 to 12 in output order
 *    Case 2:  RANK in the sorting group, the second reproduction query of the issue with the sort key (b desc, a): ROWNUM is 1 to 12 in output order
 *    Case 3:  LEAD and LAG in the sorting group: ROWNUM is 1 to 12 in output order
 *    Case 4:  NTILE, FIRST_VALUE and LAST_VALUE in the sorting group: ROWNUM is 1 to 12 in output order
 *    Case 5:  three evaluation groups, the last one sorts: ROWNUM is 1 to 12 in output order
 *    Case 6:  INST_NUM () and an expression over ROWNUM: both follow the output order
 *    Case 7:  ROWNUM <= 5 with LEAD in the sorting group: the first 5 rows keep ROWNUM 1 to 5
 *    Case 8:  ROWNUM between 3 and 8 with LEAD in the sorting group, the selected-ROWNUM pair of Case 11: the rows keep ROWNUM 3 to 8 and LEAD comes from all rows
 *    Case 9:  LIMIT: the first 4 rows of the output keep ROWNUM 1 to 4
 *    Case 10: only the first group, which skips its sort, is unchanged by the fix (control)
 *    Case 11: ROWNUM range without a selected ROWNUM, LEAD and LAG in the sorting group: values come from all rows
 *    Case 12: ROWNUM range without a selected ROWNUM, NTILE, FIRST_VALUE and LAST_VALUE in the sorting group: values come from all rows
 *    Case 13: the trace of Case 1 shows that the first group skips its sort and the second group sorts: ROWNUM is 1 to 12 in output order
 *    Case 14: the trace of Case 10 shows that its only group skips its sort (control)
 */
drop table if exists t27989;
create table t27989 (a int, b int, c int);
insert into t27989 select rownum, rownum mod 3, rownum mod 2 from db_class limit 12;
create index i_t27989_a on t27989 (a);

evaluate 'Case 1: SUM in the sorting group, ROWNUM is 1 to 12 in output order';
select rownum, a, row_number () over (order by a), sum (c) over (order by b, a) from t27989 where a > 0;

evaluate 'Case 2: RANK in the sorting group, ROWNUM is 1 to 12 in output order';
select rownum, a, row_number () over (order by a), rank () over (order by b desc, a) from t27989 where a > 0;

evaluate 'Case 3: LEAD and LAG in the sorting group, ROWNUM is 1 to 12 in output order';
select rownum, a, sum (c) over (order by a), lead (a) over (order by b, a), lag (a, 2) over (order by b, a) from t27989 where a > 0;

evaluate 'Case 4: NTILE, FIRST_VALUE and LAST_VALUE in the sorting group, ROWNUM is 1 to 12 in output order';
select rownum, a, sum (c) over (order by a), ntile (4) over (order by b, a), first_value (a) over (order by b, a), last_value (a) over (order by b, a) from t27989 where a > 0;

evaluate 'Case 5: three evaluation groups, ROWNUM is 1 to 12 in output order';
select rownum, a, row_number () over (order by a), count (*) over (order by c, a), sum (a) over (order by b, a) from t27989 where a > 0;

evaluate 'Case 6: INST_NUM () and an expression over ROWNUM follow the output order';
select inst_num (), rownum + 100, a, row_number () over (order by a), sum (c) over (order by b, a) from t27989 where a > 0;

evaluate 'Case 7: ROWNUM <= 5 with LEAD in the sorting group, the first 5 rows keep ROWNUM 1 to 5';
select rownum, a, row_number () over (order by a), lead (a) over (order by b, a) from t27989 where a > 0 and rownum <= 5;

evaluate 'Case 8: ROWNUM between 3 and 8 with LEAD in the sorting group, the rows keep ROWNUM 3 to 8 and LEAD comes from all rows (the selected-ROWNUM pair of Case 11)';
select rownum, a, max (a) over (order by a), lead (a) over (order by b, a) from t27989 where a > 0 and rownum between 3 and 8;

evaluate 'Case 9: LIMIT keeps ROWNUM 1 to 4 on the first 4 output rows';
select rownum, a, row_number () over (order by a), sum (c) over (order by b, a) from t27989 where a > 0 limit 4;

evaluate 'Case 10: only the first group, which skips its sort, ROWNUM is 1 to 12 as before the fix (control)';
select rownum, a, row_number () over (order by a), lead (a) over (order by a) from t27989 where a > 0;

-- unlike Case 8, no ROWNUM is selected here, only the range in WHERE uses it
evaluate 'Case 11: ROWNUM range without a selected ROWNUM, LEAD and LAG of the sorting group are computed from all rows';
select a, max (a) over (order by a), lead (a) over (order by b, a), lag (a, 2) over (order by b, a) from t27989 where a > 0 and rownum between 3 and 8;

evaluate 'Case 12: ROWNUM range without a selected ROWNUM, NTILE, FIRST_VALUE and LAST_VALUE of the sorting group are computed from all rows';
select a, max (a) over (order by a), ntile (4) over (order by b, a), first_value (a) over (order by b, a), last_value (a) over (order by b, a) from t27989 where a > 0 and rownum between 3 and 8;

-- the query of Case 1 with the recompile hint: the same text would reuse the cached plan of Case 1, and the
-- trace would then depend on the plan cache, so Cases 13 and 14 compile their plans again
evaluate 'Case 13: the trace of Case 1 shows the first group skipping its sort and the second group sorting, ROWNUM is 1 to 12 in output order; result = first ANALYTIC line sort: false, second sort: true';
set trace on;
select /*+ recompile */ rownum, a, row_number () over (order by a), sum (c) over (order by b, a) from t27989 where a > 0;
show trace;
set trace off;

-- the query of Case 10 with the recompile hint, for the same reason as Case 13
evaluate 'Case 14: the trace of the single group shows that its sort is skipped (control); result = one ANALYTIC line, sort: false';
set trace on;
select /*+ recompile */ rownum, a, row_number () over (order by a), lead (a) over (order by a) from t27989 where a > 0;
show trace;
set trace off;

drop table t27989;
