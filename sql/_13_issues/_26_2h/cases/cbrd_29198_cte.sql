/**
 *  This test case verifies CBRD-29198: a CTE of a subquery that ran as a parallel job reads the partitions of the bind value it runs with
 *
 *  A statement with two or more uncorrelated subqueries can run each of them as a parallel job. When such a
 *  subquery reads a CTE over a partitioned table, the pruned partition list of the CTE stayed in the cached plan,
 *  and the next execution with another bind value read the partitions of the execution before it: it lost rows
 *  and raised no error. The fix clears the CTE at the end of every execution.
 *  Each case runs one prepared statement with several bind values, each time followed by its twin with the
 *  no_parallel_subquery hint, whose rows must be the same.
 *
 *  Coverage:
 *    Case 1:  list partitions
 *    Case 2:  range partitions, one partition at a time and a range over several
 *    Case 3:  hash partitions
 *    Case 4:  a CTE without the materialize hint that is read twice
 *    Case 5:  a CTE that is a union all over two partitioned tables
 *    Case 6:  a bind value that no partition holds, then one that a partition holds
 *    Case 7:  the trace of the second execution names the partition of its own bind value
 *    Case 8:  the statements of Cases 2 to 5 run their subqueries as parallel jobs too - the parallel workers line
 *             under SUBQUERY (uncorrelated), as in Case 7 for the statement of Cases 1 and 6
 */

drop table if exists t_list, t_range, t_hash, t_other;

create table t_list (pk int, v int) partition by list (pk) (partition pa values in (1), partition pb values in (2));
create table t_range (pk int, v int) partition by range (pk) (partition ra values less than (2), partition rb values less than (3), partition rc values less than maxvalue);
create table t_hash (pk int, v int) partition by hash (pk) partitions 4;
insert into t_range select 1, level from db_root connect by level <= 30;
insert into t_range select 2, level from db_root connect by level <= 50;
insert into t_range select 5, level from db_root connect by level <= 70;
insert into t_list select pk, v from t_range where pk < 3;
insert into t_hash select pk, v from t_range;
create table t_other (a int);
insert into t_other select level from db_root connect by level <= 30;
-- no update statistics here: with statistics these small tables get a plan that runs the subqueries one after another

evaluate 'Case 1: list partitions';
prepare q_par from 'select z.s, z.t, y.m from (with c as (select /*+ materialize */ v from t_list where pk = ?) select count(*) s, sum(v) t from c) z, (select count(*) m from t_other) y';
prepare q_ser from 'select /*+ no_parallel_subquery */ z.s, z.t, y.m from (with c as (select /*+ materialize */ v from t_list where pk = ?) select count(*) s, sum(v) t from c) z, (select count(*) m from t_other) y';
execute q_par using 1;
execute q_ser using 1;
execute q_par using 2;
execute q_ser using 2;
execute q_par using 1;
execute q_ser using 1;
deallocate prepare q_par;
deallocate prepare q_ser;

evaluate 'Case 2: range partitions, one partition at a time and a range over several';
prepare q_par from 'select z.s, z.t, y.m from (with c as (select /*+ materialize */ v from t_range where pk = ?) select count(*) s, sum(v) t from c) z, (select count(*) m from t_other) y';
prepare q_ser from 'select /*+ no_parallel_subquery */ z.s, z.t, y.m from (with c as (select /*+ materialize */ v from t_range where pk = ?) select count(*) s, sum(v) t from c) z, (select count(*) m from t_other) y';
execute q_par using 1;
execute q_ser using 1;
execute q_par using 2;
execute q_ser using 2;
execute q_par using 5;
execute q_ser using 5;
deallocate prepare q_par;
deallocate prepare q_ser;
prepare q_par from 'select z.s, z.t, y.m from (with c as (select /*+ materialize */ v from t_range where pk >= ? and pk <= ?) select count(*) s, sum(v) t from c) z, (select count(*) m from t_other) y';
prepare q_ser from 'select /*+ no_parallel_subquery */ z.s, z.t, y.m from (with c as (select /*+ materialize */ v from t_range where pk >= ? and pk <= ?) select count(*) s, sum(v) t from c) z, (select count(*) m from t_other) y';
execute q_par using 1, 1;
execute q_ser using 1, 1;
execute q_par using 2, 5;
execute q_ser using 2, 5;
execute q_par using 1, 2;
execute q_ser using 1, 2;
deallocate prepare q_par;
deallocate prepare q_ser;

evaluate 'Case 3: hash partitions';
prepare q_par from 'select z.s, z.t, y.m from (with c as (select /*+ materialize */ v from t_hash where pk = ?) select count(*) s, sum(v) t from c) z, (select count(*) m from t_other) y';
prepare q_ser from 'select /*+ no_parallel_subquery */ z.s, z.t, y.m from (with c as (select /*+ materialize */ v from t_hash where pk = ?) select count(*) s, sum(v) t from c) z, (select count(*) m from t_other) y';
execute q_par using 1;
execute q_ser using 1;
execute q_par using 2;
execute q_ser using 2;
execute q_par using 5;
execute q_ser using 5;
deallocate prepare q_par;
deallocate prepare q_ser;

evaluate 'Case 4: a CTE without the materialize hint that is read twice';
prepare q_par from 'select z.s, z.t, y.m from (with c as (select v from t_range where pk = ?) select count(*) s, sum(x.v) t from c x, c w where x.v = w.v) z, (select count(*) m from t_other) y';
prepare q_ser from 'select /*+ no_parallel_subquery */ z.s, z.t, y.m from (with c as (select v from t_range where pk = ?) select count(*) s, sum(x.v) t from c x, c w where x.v = w.v) z, (select count(*) m from t_other) y';
execute q_par using 1;
execute q_ser using 1;
execute q_par using 2;
execute q_ser using 2;
execute q_par using 5;
execute q_ser using 5;
deallocate prepare q_par;
deallocate prepare q_ser;

evaluate 'Case 5: a CTE that is a union all over two partitioned tables';
prepare q_par from 'select z.s, z.t, y.m from (with c as (select /*+ materialize */ v from t_list where pk = ? union all select v from t_hash where pk = ?) select count(*) s, sum(v) t from c) z, (select count(*) m from t_other) y';
prepare q_ser from 'select /*+ no_parallel_subquery */ z.s, z.t, y.m from (with c as (select /*+ materialize */ v from t_list where pk = ? union all select v from t_hash where pk = ?) select count(*) s, sum(v) t from c) z, (select count(*) m from t_other) y';
execute q_par using 1, 1;
execute q_ser using 1, 1;
execute q_par using 2, 5;
execute q_ser using 2, 5;
execute q_par using 1, 2;
execute q_ser using 1, 2;
deallocate prepare q_par;
deallocate prepare q_ser;

evaluate 'Case 6: a bind value that no partition holds, then one that a partition holds';
prepare q_par from 'select z.s, z.t, y.m from (with c as (select /*+ materialize */ v from t_list where pk = ?) select count(*) s, sum(v) t from c) z, (select count(*) m from t_other) y';
prepare q_ser from 'select /*+ no_parallel_subquery */ z.s, z.t, y.m from (with c as (select /*+ materialize */ v from t_list where pk = ?) select count(*) s, sum(v) t from c) z, (select count(*) m from t_other) y';
execute q_par using 9;
execute q_ser using 9;
execute q_par using 2;
execute q_ser using 2;
execute q_par using 9;
execute q_ser using 9;
execute q_par using 1;
execute q_ser using 1;
deallocate prepare q_par;
deallocate prepare q_ser;

evaluate 'Case 7: the trace of the second execution names the partition of its own bind value';
set trace on;
-- an execution of a prepared statement keeps the query plan a former testcase left in the session: show it away first
select count(*) from t_other;
show trace;
prepare q_par from 'select z.s, z.t, y.m from (with c as (select /*+ materialize */ v from t_list where pk = ?) select count(*) s, sum(v) t from c) z, (select count(*) m from t_other) y';
execute q_par using 1;
show trace;
execute q_par using 2;
show trace;
deallocate prepare q_par;

evaluate 'Case 8: the statements of Cases 2 to 5 run their subqueries as parallel jobs too';
prepare q_par from 'select z.s, z.t, y.m from (with c as (select /*+ materialize */ v from t_range where pk = ?) select count(*) s, sum(v) t from c) z, (select count(*) m from t_other) y';
execute q_par using 2;
show trace;
deallocate prepare q_par;
prepare q_par from 'select z.s, z.t, y.m from (with c as (select /*+ materialize */ v from t_range where pk >= ? and pk <= ?) select count(*) s, sum(v) t from c) z, (select count(*) m from t_other) y';
execute q_par using 2, 5;
show trace;
deallocate prepare q_par;
prepare q_par from 'select z.s, z.t, y.m from (with c as (select /*+ materialize */ v from t_hash where pk = ?) select count(*) s, sum(v) t from c) z, (select count(*) m from t_other) y';
execute q_par using 2;
show trace;
deallocate prepare q_par;
prepare q_par from 'select z.s, z.t, y.m from (with c as (select v from t_range where pk = ?) select count(*) s, sum(x.v) t from c x, c w where x.v = w.v) z, (select count(*) m from t_other) y';
execute q_par using 2;
show trace;
deallocate prepare q_par;
prepare q_par from 'select z.s, z.t, y.m from (with c as (select /*+ materialize */ v from t_list where pk = ? union all select v from t_hash where pk = ?) select count(*) s, sum(v) t from c) z, (select count(*) m from t_other) y';
execute q_par using 2, 5;
show trace;
deallocate prepare q_par;
set trace off;

drop table t_list, t_range, t_hash, t_other;
