/**
 *  This test case verifies CBRD-29168: a click counter must follow a row that its increment moves to another partition
 *
 *  INCR and DECR of the partition key can move the row to another partition, where it gets a new OID. The server
 *  collected the OID of every increment of a SELECT before it ran the first one, so an increment that ran after the
 *  move went to the deleted old version and brought it back to life: the table had the row twice, each copy with
 *  a part of the increments. With an index on the other column, or with a second move, a debug server
 *  stopped at an assertion.
 *  The other increments of the row now go to where the row is.
 *
 *  The increments of a partitioned table run from the last one of the select list to the first one, so the server
 *  without the fix fails only when the partition key is not the first one of the list.
 *  Each case reads the rows of its table by a heap scan and again by the primary key. The last case reads them by the
 *  index on c instead of the primary key. The cases with a transaction read them before and after its end.
 *  The plans of the reads in the first and the last case show the scans.
 *  The row locks of FOR UPDATE are checked by the shell TC cbrd_29168.
 *
 *  Coverage:
 *    Case 1:  the partition key is the second of two increments, one row holds both
 *    Case 2:  the partition key is the first of two increments, one row holds both
 *    Case 3:  the partition key is the last of three increments, one row holds all
 *    Case 4:  DECR moves the row back to the lower partition, one row holds both changes
 *    Case 5:  FOR UPDATE on the SELECT, one row holds both increments
 *    Case 6:  WITH INCREMENT FOR of both columns, one row holds both increments
 *    Case 7:  a join with increments of two rows of one partition, each row holds its own
 *    Case 8:  no row moves, one row holds both increments
 *    Case 9:  no partition takes the new key, the SELECT fails with an error and the row keeps its values
 *    Case 10: a row that the transaction updated before, ROLLBACK takes back the update and both increments
 *    Case 11: a row that the transaction updated before, COMMIT keeps the update and both increments
 *    Case 12: a row that the transaction did not update, ROLLBACK keeps both increments
 *    Case 13: Case 12 at REPEATABLE READ
 *    Case 14: INCR moves the row and DECR moves it back in one SELECT, one row holds the increment of c
 *    Case 15: Case 1 on a table with an index on the other column, one row holds both increments
 */

--+ holdcas on;

drop table if exists t_cnt_move;
drop table if exists t_cnt_move_c;

create table t_cnt_move (id int, v int, c int, w int, constraint pk_cnt_move primary key (id, v))
partition by range (v) (partition p0 values less than (100), partition p1 values less than (200));
insert into t_cnt_move values (1, 99, 0, 0), (2, 99, 0, 0), (3, 99, 0, 0), (4, 100, 0, 0), (5, 99, 0, 0);
insert into t_cnt_move values (6, 99, 0, 0), (7, 99, 0, 0), (8, 99, 0, 0), (9, 50, 0, 0), (10, 50, 0, 0);
insert into t_cnt_move values (11, 199, 0, 0), (12, 99, 0, 0), (13, 99, 0, 0), (14, 99, 0, 0), (15, 99, 0, 0);

evaluate 'Case 1: the partition key is the second of two increments, one row holds both';
select incr (c), incr (v) from t_cnt_move where id = 1;
--@queryplan
select id, v, c, w from t_cnt_move where id = 1 using index none order by id, v;
--@queryplan
select id, v, c, w from t_cnt_move where id = 1 and v > 0 using index pk_cnt_move order by id, v;

evaluate 'Case 2: the partition key is the first of two increments, one row holds both';
select incr (v), incr (c) from t_cnt_move where id = 2;
select id, v, c, w from t_cnt_move where id = 2 using index none order by id, v;
select id, v, c, w from t_cnt_move where id = 2 and v > 0 using index pk_cnt_move order by id, v;

evaluate 'Case 3: the partition key is the last of three increments, one row holds all';
select incr (c), decr (w), incr (v) from t_cnt_move where id = 3;
select id, v, c, w from t_cnt_move where id = 3 using index none order by id, v;
select id, v, c, w from t_cnt_move where id = 3 and v > 0 using index pk_cnt_move order by id, v;

evaluate 'Case 4: DECR moves the row back to the lower partition, one row holds both changes';
select incr (c), decr (v) from t_cnt_move where id = 4;
select id, v, c, w from t_cnt_move where id = 4 using index none order by id, v;
select id, v, c, w from t_cnt_move where id = 4 and v > 0 using index pk_cnt_move order by id, v;

evaluate 'Case 5: FOR UPDATE on the SELECT, one row holds both increments';
select incr (c), incr (v) from t_cnt_move where id = 6 for update;
select id, v, c, w from t_cnt_move where id = 6 using index none order by id, v;
select id, v, c, w from t_cnt_move where id = 6 and v > 0 using index pk_cnt_move order by id, v;

evaluate 'Case 6: WITH INCREMENT FOR of both columns, one row holds both increments';
select id from t_cnt_move where id = 7 with increment for c, v;
select id, v, c, w from t_cnt_move where id = 7 using index none order by id, v;
select id, v, c, w from t_cnt_move where id = 7 and v > 0 using index pk_cnt_move order by id, v;

evaluate 'Case 7: a join with increments of two rows of one partition, each row holds its own';
select incr (a.c), incr (b.c), incr (a.v) from t_cnt_move a, t_cnt_move b where a.id = 8 and b.id = 9;
select id, v, c, w from t_cnt_move where id in (8, 9) using index none order by id, v;
select id, v, c, w from t_cnt_move where id in (8, 9) and v > 0 using index pk_cnt_move order by id, v;

evaluate 'Case 8: no row moves, one row holds both increments';
select incr (c), incr (v) from t_cnt_move where id = 10;
select id, v, c, w from t_cnt_move where id = 10 using index none order by id, v;
select id, v, c, w from t_cnt_move where id = 10 and v > 0 using index pk_cnt_move order by id, v;

evaluate 'Case 9: no partition takes the new key, the SELECT fails with an error and the row keeps its values';
select incr (v), incr (c) from t_cnt_move where id = 11;
select id, v, c, w from t_cnt_move where id = 11 using index none order by id, v;
select id, v, c, w from t_cnt_move where id = 11 and v > 0 using index pk_cnt_move order by id, v;

evaluate 'Case 10: a row that the transaction updated before, ROLLBACK takes back the update and both increments';
autocommit off;
update t_cnt_move set w = 7 where id = 12;
select incr (c), incr (v) from t_cnt_move where id = 12;
select id, v, c, w from t_cnt_move where id = 12 using index none order by id, v;
select id, v, c, w from t_cnt_move where id = 12 and v > 0 using index pk_cnt_move order by id, v;
rollback;
select id, v, c, w from t_cnt_move where id = 12 using index none order by id, v;
select id, v, c, w from t_cnt_move where id = 12 and v > 0 using index pk_cnt_move order by id, v;
commit;
autocommit on;

evaluate 'Case 11: a row that the transaction updated before, COMMIT keeps the update and both increments';
autocommit off;
update t_cnt_move set w = 7 where id = 13;
select incr (c), incr (v) from t_cnt_move where id = 13;
select id, v, c, w from t_cnt_move where id = 13 using index none order by id, v;
select id, v, c, w from t_cnt_move where id = 13 and v > 0 using index pk_cnt_move order by id, v;
commit;
select id, v, c, w from t_cnt_move where id = 13 using index none order by id, v;
select id, v, c, w from t_cnt_move where id = 13 and v > 0 using index pk_cnt_move order by id, v;
commit;
autocommit on;

evaluate 'Case 12: a row that the transaction did not update, ROLLBACK keeps both increments';
autocommit off;
select incr (c), incr (v) from t_cnt_move where id = 14;
select id, v, c, w from t_cnt_move where id = 14 using index none order by id, v;
select id, v, c, w from t_cnt_move where id = 14 and v > 0 using index pk_cnt_move order by id, v;
rollback;
select id, v, c, w from t_cnt_move where id = 14 using index none order by id, v;
select id, v, c, w from t_cnt_move where id = 14 and v > 0 using index pk_cnt_move order by id, v;
commit;
autocommit on;

evaluate 'Case 13: Case 12 at REPEATABLE READ';
autocommit off;
set transaction isolation level repeatable read;
select incr (c), incr (v) from t_cnt_move where id = 15;
select id, v, c, w from t_cnt_move where id = 15 using index none order by id, v;
select id, v, c, w from t_cnt_move where id = 15 and v > 0 using index pk_cnt_move order by id, v;
rollback;
select id, v, c, w from t_cnt_move where id = 15 using index none order by id, v;
select id, v, c, w from t_cnt_move where id = 15 and v > 0 using index pk_cnt_move order by id, v;
commit;
set transaction isolation level read committed;
commit;
autocommit on;

-- the last two cases, because a debug server without the fix stops in each
evaluate 'Case 14: INCR moves the row and DECR moves it back in one SELECT, one row holds the increment of c';
select incr (c), decr (v), incr (v) from t_cnt_move where id = 5;
select id, v, c, w from t_cnt_move where id = 5 using index none order by id, v;
select id, v, c, w from t_cnt_move where id = 5 and v > 0 using index pk_cnt_move order by id, v;

evaluate 'Case 15: Case 1 on a table with an index on the other column, one row holds both increments';
create table t_cnt_move_c (id int, v int, c int, primary key (id, v), index i_cnt_move_c (c))
partition by range (v) (partition p0 values less than (100), partition p1 values less than (200));
insert into t_cnt_move_c values (1, 99, 0);
select incr (c), incr (v) from t_cnt_move_c where id = 1;
--@queryplan
select id, v, c from t_cnt_move_c where id = 1 using index none order by id, v;
--@queryplan
select id, v, c from t_cnt_move_c where c > 0 using index i_cnt_move_c order by id, v;

drop table t_cnt_move_c;
drop table t_cnt_move;

--+ holdcas off;
