/**
 *  This test case verifies CBRD-26006: Scale range extension and Floating-Point NUMERIC type support
 *
 *  Numeric key limit optimization (rownum with huge NUMERIC values)
 *
 *  Coverage:
 *    Case 1:  Numeric key limit optimization: rownum with huge NUMERIC values
 *    Case 2:  rownum > -HUGE (one-sided, negative-huge lower; key limit dropped -> return all rows)
 *    Case 3:  rownum >= -HUGE (one-sided, negative-huge lower; key limit dropped -> return all rows)
 *    Case 4:  rownum < -HUGE (one-sided, negative-huge upper -> key_limit_upper = 0 -> 0 rows)
 *    Case 5:  rownum <= -HUGE (one-sided, negative-huge upper -> key_limit_upper = 0 -> 0 rows)
 *    Case 6:  rownum > +HUGE (one-sided, positive-huge lower; key limit dropped -> rownum predicate false -> 0 rows)
 *    Case 7:  rownum >= +HUGE (one-sided, positive-huge lower; key limit dropped -> rownum predicate false -> 0 rows)
 *    Case 8:  rownum < +HUGE (one-sided, positive-huge upper -> key_limit_upper = -1 -> return all rows)
 *    Case 9:  rownum <= +HUGE (one-sided, positive-huge upper -> key_limit_upper = -1 -> return all rows)
 *    Case 10:  5 < rownum AND rownum < +HUGE (two-sided, upper overflow -> no upper bound -> all rows after rownum > 5)
 *    Case 11:  -HUGE <= rownum AND rownum <= 5 (two-sided, lower overflow -> key_limit_lower = 0 -> 5 rows)
 *    Case 12:  5 <= rownum AND rownum <= +HUGE (two-sided, upper overflow -> no upper bound -> all rows from rownum >= 5)
 *    Case 13:  rownum = +HUGE (lower = BIGINT_MAX / upper = -1 -> 0 rows)
 *    Case 14:  rownum = -HUGE (both lower and upper = 0 -> 0 rows)
 *    Case 15:  -HUGE < rownum AND rownum < 5 -> 4 rows, and rownum BETWEEN -HUGE AND a SHORT 5 -> 5 rows (case1: left=INARITH fetch succeeds)
 *    Case 16:  rownum BETWEEN -HUGE AND 5 (case2: left=POS_VALUE[int] fetch succeeds -> 5 rows)
 *    Case 17:  BIGINT < rownum AND rownum < HUGE -> 0 rows, and -HUGE < rownum AND rownum < HUGE -> 10 rows (case3: two-sided overflow)
 *    Case 18:  rownum BETWEEN BIGINT AND HUGE -> 0 rows, and BETWEEN -HUGE AND HUGE -> all 10 rows (case4: lower overflow -> 0, upper overflow -> -1)
 *    Case 19:  rownum predicate within BIGINT range (existing behavior preserved)
 *    Case 20:  LIMIT clause: negative result preserves error handling
 *    Case 21:  LIMIT clause with NUMERIC values exceeding BIGINT range
 *    Case 22:  Host variable bound to NUMERIC exceeding BIGINT range (handled identically)
 */

evaluate 'Case 1: Numeric key limit optimization: rownum with huge NUMERIC values';
-- setup
drop table if exists t;
create table t (id int, a varchar(20));
insert into t values (1,'a'),(2,'b'),(3,'c'),(4,'d'),(5,'e'),(6,'f'),(7,'g'),(8,'h'),(9,'i'),(10,'j');
create index i_t_all on t(id, a);

evaluate 'Case 2: rownum > -HUGE (one-sided, negative-huge lower; key limit dropped -> return all rows)';
select /*+ recompile */ id, a from t where id > 0 and rownum > -10000000000000000000000000000000000000000000000 order by id;
-- Expected: 10 rows

evaluate 'Case 3: rownum >= -HUGE (one-sided, negative-huge lower; key limit dropped -> return all rows)';
select /*+ recompile */ id, a from t where id > 0 and rownum >= -10000000000000000000000000000000000000000000000 order by id;
-- Expected: 10 rows

evaluate 'Case 4: rownum < -HUGE (one-sided, negative-huge upper -> key_limit_upper = 0 -> 0 rows)';
select /*+ recompile */ id, a from t where id > 0 and rownum < -10000000000000000000000000000000000000000000000 order by id;
-- Expected: 0 rows

evaluate 'Case 5: rownum <= -HUGE (one-sided, negative-huge upper -> key_limit_upper = 0 -> 0 rows)';
select /*+ recompile */ id, a from t where id > 0 and rownum <= -10000000000000000000000000000000000000000000000 order by id;
-- Expected: 0 rows

evaluate 'Case 6: rownum > +HUGE (one-sided, positive-huge lower; key limit dropped -> rownum predicate false -> 0 rows)';
select /*+ recompile */ id, a from t where id > 0 and rownum > 10000000000000000000000000000000000000000000000 order by id;
-- Expected: 0 rows

evaluate 'Case 7: rownum >= +HUGE (one-sided, positive-huge lower; key limit dropped -> rownum predicate false -> 0 rows)';
select /*+ recompile */ id, a from t where id > 0 and rownum >= 10000000000000000000000000000000000000000000000 order by id;
-- Expected: 0 rows

evaluate 'Case 8: rownum < +HUGE (one-sided, positive-huge upper -> key_limit_upper = -1 -> return all rows)';
select /*+ recompile */ id, a from t where id > 0 and rownum < 10000000000000000000000000000000000000000000000 order by id;
-- Expected: 10 rows

evaluate 'Case 9: rownum <= +HUGE (one-sided, positive-huge upper -> key_limit_upper = -1 -> return all rows)';
select /*+ recompile */ id, a from t where id > 0 and rownum <= 10000000000000000000000000000000000000000000000 order by id;
-- Expected: 10 rows

evaluate 'Case 10: 5 < rownum AND rownum < +HUGE (two-sided, upper overflow -> no upper bound -> all rows after rownum > 5)';
select /*+ recompile */ id, a from t where id > 0 and 5 < rownum and rownum < 10000000000000000000000000000000000000000000000 order by id;
-- Expected: 5 rows (rownum 6..10)

evaluate 'Case 11: -HUGE <= rownum AND rownum <= 5 (two-sided, lower overflow -> key_limit_lower = 0 -> 5 rows)';
select /*+ recompile */ id, a from t where id > 0 and -10000000000000000000000000000000000000000000000 <= rownum and rownum <= 5 order by id;
-- Expected: 5 rows (rownum 1..5)

evaluate 'Case 12: 5 <= rownum AND rownum <= +HUGE (two-sided, upper overflow -> no upper bound -> all rows from rownum >= 5)';
select /*+ recompile */ id, a from t where id > 0 and 5 <= rownum and rownum <= 10000000000000000000000000000000000000000000000 order by id;
-- Expected: 6 rows (rownum 5..10)

evaluate 'Case 13: rownum = +HUGE (lower = BIGINT_MAX / upper = -1 -> 0 rows)';
select /*+ recompile */ id, a from t where id > 0 and rownum = 10000000000000000000000000000000000000000000000 order by id;
-- Expected: 0 rows

evaluate 'Case 14: rownum = -HUGE (both lower and upper = 0 -> 0 rows)';
select /*+ recompile */ id, a from t where id > 0 and rownum = -10000000000000000000000000000000000000000000000 order by id;
-- Expected: 0 rows

evaluate 'Case 15: -HUGE < rownum AND rownum < 5 -> 4 rows, and rownum BETWEEN -HUGE AND a SHORT 5 -> 5 rows (case1: left=INARITH fetch succeeds)';
select /*+ recompile */ id, a from t where id > 0 and -10000000000000000000000000000000000000000000000 < rownum and rownum < 5 order by id;
-- Expected: 4 rows (rownum 1..4)
select /*+ recompile */ id, a from t where id > 0 and rownum between -10000000000000000000000000000000000000000000000 and cast(5 as short) order by id;
-- Expected: 5 rows (rownum 1..5)

evaluate 'Case 16: rownum BETWEEN -HUGE AND 5 (case2: left=POS_VALUE[int] fetch succeeds -> 5 rows)';
select /*+ recompile */ id, a from t where id > 0 and rownum between -10000000000000000000000000000000000000000000000 and 5 order by id;
-- Expected: 5 rows (rownum 1..5)

evaluate 'Case 17: BIGINT < rownum AND rownum < HUGE -> 0 rows, and -HUGE < rownum AND rownum < HUGE -> 10 rows (case3: two-sided overflow)';
select /*+ recompile */ id, a from t where id > 0 and 1000000000000000000 < rownum and rownum < 10000000000000000000000000000000000000000000001 order by id;
-- Expected: 0 rows
select /*+ recompile */ id, a from t where id > 0 and -10000000000000000000000000000000000000000000 < rownum and rownum < 10000000000000000000000000000000000000000000001 order by id;
-- Expected: 10 rows

evaluate 'Case 18: rownum BETWEEN BIGINT AND HUGE -> 0 rows, and BETWEEN -HUGE AND HUGE -> all 10 rows (case4: lower overflow -> 0, upper overflow -> -1)';
select /*+ recompile */ id, a from t where id > 0 and rownum between 1000000000000000000 and 10000000000000000000000000000000000000000000000 order by id;
-- Expected: 0 rows
select /*+ recompile */ id, a from t where id > 0 and rownum between -10000000000000000000000000000000000000000000 and 10000000000000000000000000000000000000000000000 order by id;
-- Expected: 10 rows

evaluate 'Case 19: rownum predicate within BIGINT range (existing behavior preserved)';
select /*+ recompile */ id, a from t where id > 0 and rownum > 3 and rownum <= 7 order by id;
-- Expected: 4 rows (rownum 4..7)

evaluate 'Case 20: LIMIT clause: negative result preserves error handling';
select id, a from t where id > 0 order by id limit -1;
-- Expected: Error -493 (ER_PT_SYNTAX, negative LIMIT rejected at parse stage)

evaluate 'Case 21: LIMIT clause with NUMERIC values exceeding BIGINT range';
select id, a from t where id > 0 order by id limit 10000000000000000000000000000000000000000000000;
-- Expected: 10 rows
select id, a from t where id > 0 order by id limit 10000000000000000000000000000000000000000000000, 1;
-- Expected: 0 rows
select id, a from t where id > 0 order by id limit 1, 10000000000000000000000000000000000000000000000;
-- Expected: 9 rows
select id, a from t where id > 0 order by id limit 10000000000000000000000000000000000000000000000, 10000000000000000000000000000000000000000000000;
-- Expected: 0 rows

evaluate 'Case 22: Host variable bound to NUMERIC exceeding BIGINT range (handled identically)';
PREPARE st FROM 'select /*+ recompile */ id, a from t where id > 0 and rownum < ? order by id';
--@queryplan
EXECUTE st USING 10000000000000000000000000000000000000000000000;
-- Expected: 10 rows
DEALLOCATE PREPARE st;

drop table if exists t;
