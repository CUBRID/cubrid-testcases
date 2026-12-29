/**
 *  This test case verifies CBRD-28569: partition pruning left the error of a bound that failed to convert and went on
 *  with the scan, so a range on the partition key whose bound overflows returned no row instead of the error
 *
 *  Pruning computes each bound of a range on the partition key before the scan opens. A BETWEEN is pruned as two
 *  comparisons joined by AND, and when one bound failed to convert (an overflowing CAST) the other one still matched,
 *  so the error was neither raised nor cleared: a release build returned no row and a debug build stopped on the
 *  assertion that no error is left when the next partition is opened. An equality with the same bound already failed
 *  with the error. With the fix every such statement fails with the error of the bound, and the pruning of bounds
 *  that convert is unchanged.
 *
 *  Coverage:
 *    Case 1: an empty table - an equality, and a BETWEEN whose lower or upper bound overflows, all fail
 *    Case 2: rows in the partitions - bounds that convert prune and return the rows, an overflowing bound fails
 *    Case 3: a partition key expression (c0 + 1) - a comparison on the column or on the expression whose value
 *            overflows fails, bounds that convert return the rows
 */

drop table if exists t0;
drop table if exists t2;
create table t0 (c0 bigint) partition by range (c0)
  (partition p0 values less than (-391570539), partition p1 values less than (1991254098),
   partition p2 values less than maxvalue);

evaluate 'Case 1: an empty table';
select c0 from t0 where c0 = cast(2.1e17 as integer);
select c0 from t0 where c0 between cast(2.1e17 as integer) and -1;
select c0 from t0 where c0 between -1 and cast(2.1e17 as integer);

evaluate 'Case 2: rows in the partitions';
insert into t0 values (-500000000), (5), (2000000000);
select c0 from t0 where c0 between -10 and 10 order by 1;
select c0 from t0 where c0 >= cast(1.5e9 as integer) and c0 < 3000000000 order by 1;
select c0 from t0 where c0 between cast(2.1e17 as integer) and -1;
select c0 from t0 where c0 between -1 and cast(2.1e17 as integer);

evaluate 'Case 3: a partition key expression';
create table t2 (c0 int) partition by range (c0 + 1)
  (partition p0 values less than (0), partition p1 values less than maxvalue);
insert into t2 values (-5), (5);
select c0 from t2 where c0 = cast(2.1e17 as integer);
select c0 from t2 where c0 in (1, cast(2.1e17 as integer));
select c0 from t2 where c0 between cast(2.1e17 as integer) and 10;
select c0 from t2 where c0 + 1 between cast(2.1e17 as integer) and 10;
select c0 from t2 where c0 between 0 and 10 order by 1;
select c0 from t2 where c0 + 1 between -10 and 10 order by 1;

drop table t0;
drop table t2;
