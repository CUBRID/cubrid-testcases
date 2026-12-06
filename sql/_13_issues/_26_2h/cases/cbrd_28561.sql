/**
 *  This test case verifies CBRD-28561: partition pruning computed a CASE whose condition reads a column
 *  without a row
 *
 *  Partition pruning computes the other side of a comparison with the partition key when it takes that
 *  side for a constant. It looked at the operands of an expression but not at the condition of a CASE,
 *  so a CASE whose condition reads a column passed for a constant, and computing it without a row failed
 *  ("Internal system failure", and a debug server crashed). The fix takes such a CASE for no constant, so
 *  the scan reads every partition, and keeps pruning a CASE that reads only constants.
 *
 *  Coverage:
 *    Case 1:  simple CASE over another column, HASH partitions
 *    Case 2:  searched CASE whose condition reads a column, HASH partitions
 *    Case 3:  CASE under arithmetic, RANGE partitions
 *    Case 4:  CASE in a LIKE condition and under NOT, RANGE partitions
 *    Case 5:  a CASE over constants and a host variable still prunes to one partition
 *    Case 6:  a CASE whose condition calls RANDOM () is no constant, so the scan reads every partition
 *  Each case is checked against the same query over a table that is not partitioned, and the trace of
 *  Case 5 shows the scan of one partition.
 */

drop table if exists t_28561_h, t_28561_r, t_28561_n;

create table t_28561_h (c0 int, c1 int, c2 varchar (10)) partition by hash (c0) partitions 4;
create table t_28561_r (c0 int, c1 int, c2 varchar (10))
  partition by range (c0) (partition p0 values less than (2), partition p1 values less than (4),
                           partition p2 values less than maxvalue);
create table t_28561_n (c0 int, c1 int, c2 varchar (10));

insert into t_28561_n values (1, 1, 'a'), (2, 2, 'b'), (3, 3, 'c'), (4, 1, 'd'), (2, 5, 'ab'), (null, 1, null);
insert into t_28561_h select * from t_28561_n;
insert into t_28561_r select * from t_28561_n;

evaluate 'Case 1: simple CASE over another column, HASH partitions';
select c0, c1 from t_28561_h where c0 = (case c1 when 1 then 1 else 2 end) order by 1, 2;
select c0, c1 from t_28561_n where c0 = (case c1 when 1 then 1 else 2 end) order by 1, 2;

evaluate 'Case 2: searched CASE whose condition reads a column, HASH partitions';
-- the branches are constants: a branch that reads a column is no constant even before the fix
select c0, c1 from t_28561_h where c0 = (case when c1 > 1 then 3 else 4 end) order by 1, 2;
select c0, c1 from t_28561_n where c0 = (case when c1 > 1 then 3 else 4 end) order by 1, 2;

evaluate 'Case 3: CASE under arithmetic, RANGE partitions';
select c0, c1 from t_28561_r where c0 = (case c1 when 5 then 2 else 1 end) + 0 order by 1, 2;
select c0, c1 from t_28561_n where c0 = (case c1 when 5 then 2 else 1 end) + 0 order by 1, 2;

evaluate 'Case 4: CASE in a LIKE condition and under NOT, RANGE partitions';
select c0, c2 from t_28561_r where c0 = (case when c2 like 'a%' then 2 else 3 end) order by 1, 2;
select c0, c2 from t_28561_n where c0 = (case when c2 like 'a%' then 2 else 3 end) order by 1, 2;
select c0, c2 from t_28561_r where c0 = (case when not (c1 = 1) then 3 else 1 end) order by 1, 2;
select c0, c2 from t_28561_n where c0 = (case when not (c1 = 1) then 3 else 1 end) order by 1, 2;

evaluate 'Case 5: a CASE over constants and a host variable still prunes to one partition';
prepare s from 'select c0, c1 from t_28561_r where c0 = (case when ? = 1 then 3 else 5 end)';
-- the trace shows how many partitions of t_28561_r the scan reads
set trace on;
execute s using 1;
show trace;
set trace off;
deallocate prepare s;

evaluate 'Case 6: a CASE whose condition calls RANDOM () is no constant, so the scan reads every partition';
-- random () >= 0 always holds, so every row compares with 1, but each row draws a random number of its own: the
-- trace shows how many of the four partitions of t_28561_h the scan reads
set trace on;
select c0, c1 from t_28561_h where c0 = (case when random () >= 0 then 1 else 2 end) order by 1, 2;
show trace;
set trace off;
select c0, c1 from t_28561_n where c0 = (case when random () >= 0 then 1 else 2 end) order by 1, 2;

drop table t_28561_h, t_28561_r, t_28561_n;
