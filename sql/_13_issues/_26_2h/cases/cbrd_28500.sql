/**
 *  This test case verifies CBRD-28500: a CASE folded into its ELSE, which is a CASE typed again from CHAR to VARCHAR
 *  in a derived table or an operand of a set operation, returns the type it was planned with
 *
 *  The ELSE CASE (THEN NULL ELSE a CHAR literal) is typed CHAR, then VARCHAR once the CASE above it casts its ELSE,
 *  and typed again where a derived table or an operand of UNION ALL is. Its data type was left CHAR, the fold of
 *  CASE 1 WHEN 2 copied it without a cast, and LOWER over it, planned VARCHAR, returned CHAR: a debug server aborted
 *  in the aggregate (an accumulator planned VARCHAR with no converter) or in the check of an output column.
 *
 *  Coverage:
 *    Case 1:  MIN over the folded CASE at the top, in a derived table and in the operands of UNION ALL, and the
 *             last again with parallel(0)
 *    Case 2:  the folded CASE itself out of a derived table, with its type
 */
drop table if exists t28500;
create table t28500 (c0 integer primary key);
insert into t28500 values (-397683448), (2138312823), (1), (2), (3);

evaluate 'Case 1: MIN over LOWER of the folded CASE at the top, in a derived table and in the operands of UNION ALL; result = ab each';
select min (lower (case 1 when 2 then substr ('x', c0, c0) else (case when c0 = 5 then null else 'ab' end) end)) a from t28500;
select min (a) from (select min (lower (case 1 when 2 then substr ('x', c0, c0) else (case when c0 = 5 then null else 'ab' end) end)) a from t28500) x;
select min (a) from (select min (lower (case 1 when 2 then substr ('x', c0, c0) else (case when c0 = 5 then null else 'ab' end) end)) a from t28500 union all select min (lower (case 1 when 2 then substr ('x', c0, c0) else (case when c0 = 5 then null else 'ab' end) end)) a from t28500) x;
-- the last query again with parallel(0): the operands of UNION ALL run in the main thread, not as parallel subquery jobs, and the CASE folds the same way
select /*+ parallel(0) */ min (a) from (select min (lower (case 1 when 2 then substr ('x', c0, c0) else (case when c0 = 5 then null else 'ab' end) end)) a from t28500 union all select min (lower (case 1 when 2 then substr ('x', c0, c0) else (case when c0 = 5 then null else 'ab' end) end)) a from t28500) x;

evaluate 'Case 2: the folded CASE out of a derived table; result = ab, character varying (2)';
select a, typeof (a) from (select lower (case 1 when 2 then substr ('x', c0, c0) else (case when c0 = 5 then null else 'ab' end) end) a from t28500 where c0 = 1) x;

drop table t28500;
