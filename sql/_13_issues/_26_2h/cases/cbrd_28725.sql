/**
 *  This test case verifies CBRD-28725: a LOB file that a row loses after a savepoint is no longer deleted at commit
 *  when a rollback to that savepoint, or the rollback of a failed statement, restores the row
 *
 *  The deletion of a LOB file waits for the commit. Before the fix, a partial rollback kept that pending deletion,
 *  so the commit deleted the file of the restored row and reading its BFILE failed with -1020 (an external file was not found).
 *  Each case ends with a commit and then reads every row of t with bfile_to_bit, which reads the file.
 *  The whole file is one session that commits by hand. It makes t once with the committed rows 1 and 2, and
 *  Case 2 and Case 6 put those rows back after their check, so each case starts from rows 1 and 2.
 *
 *  Coverage:
 *    Case 1: a committed row deleted after a savepoint and restored by the rollback to it keeps its BFILE
 *    Case 2: a row inserted in the same transaction, deleted after a savepoint and restored, keeps its BFILE
 *    Case 3: a BFILE updated after a savepoint and restored by the rollback keeps its old value
 *    Case 4: an UPDATE of two rows that fails on the unique key is rolled back, and both rows keep their BFILE
 *    Case 5: nested savepoints - the rollback to the outer one restores both rows
 *    Case 6: nested savepoints - the rollback to the inner one restores only the second row
 *    Case 7: two rollbacks to the same savepoint restore both rows
 *    Case 8: a row deleted again after the rollback is gone after the commit, and the other row keeps its BFILE
 *    Case 9: the BFILE that an UPDATE on a table with a trigger wrote survives the failure of the next statement
 *    Case 10: the BFILE that an INSERT on a table with a trigger wrote survives the failure of the next statement
 *
 *  Case 9 and Case 10: a DML on a table with a trigger and no unique index runs in the client, takes a savepoint,
 *  and sends its rows to the server later, so no log record follows the savepoint. The next statement fails on
 *  the primary key of tu. Before the fix, that statement started at the LSA of the savepoint, so its rollback also
 *  undid the BFILE of the DML, and the commit deleted the file of the committed row.
 */

autocommit off;

drop table if exists t;
create table t (id int primary key, b bfile);
insert into t values (1, bit_to_bfile (X'4141')), (2, bit_to_bfile (X'4242'));
commit;

evaluate 'Case 1: a committed row deleted after a savepoint and restored keeps its BFILE';
savepoint s1;
delete from t where id = 1;
rollback to savepoint s1;
commit;
select id, bfile_to_bit (b) from t order by id;

evaluate 'Case 2: a row inserted in the same transaction, deleted after a savepoint and restored, keeps its BFILE';
insert into t values (3, bit_to_bfile (X'4343'));
savepoint s1;
delete from t where id = 3;
rollback to savepoint s1;
commit;
select id, bfile_to_bit (b) from t order by id;
delete from t where id = 3;
commit;

evaluate 'Case 3: a BFILE updated after a savepoint and restored keeps its old value';
savepoint s1;
update t set b = bit_to_bfile (X'5A5A') where id = 1;
rollback to savepoint s1;
commit;
select id, bfile_to_bit (b) from t order by id;

evaluate 'Case 4: an UPDATE of two rows that fails on the unique key is rolled back and both rows keep their BFILE';
-- The answer has Error:-975 because CTP runs with ha_mode=yes, and with HA the unique key check reports
-- ER_REPL_MULTI_UPDATE_UNIQUE_VIOLATION at the same point. csql without HA reports the unique key violation.
update t set b = bit_to_bfile (X'5A5A'), id = 1;
commit;
select id, bfile_to_bit (b) from t order by id;

evaluate 'Case 5: nested savepoints - the rollback to the outer one restores both rows';
savepoint s1;
delete from t where id = 1;
savepoint s2;
delete from t where id = 2;
rollback to savepoint s1;
commit;
select id, bfile_to_bit (b) from t order by id;

evaluate 'Case 6: nested savepoints - the rollback to the inner one restores only the second row';
savepoint s1;
delete from t where id = 1;
savepoint s2;
delete from t where id = 2;
rollback to savepoint s2;
commit;
select id, bfile_to_bit (b) from t order by id;
insert into t values (1, bit_to_bfile (X'4141'));
commit;

evaluate 'Case 7: two rollbacks to the same savepoint restore both rows';
savepoint s1;
delete from t where id = 1;
rollback to savepoint s1;
delete from t where id = 2;
rollback to savepoint s1;
commit;
select id, bfile_to_bit (b) from t order by id;

evaluate 'Case 8: a row deleted again after the rollback is gone and the other row keeps its BFILE';
savepoint s1;
delete from t where id = 1;
rollback to savepoint s1;
delete from t where id = 1;
commit;
select id, bfile_to_bit (b) from t order by id;

evaluate 'Case 9: the BFILE that an UPDATE on a table with a trigger wrote survives the failure of the next statement';
drop table if exists tu, t_upd, t_ins;
create table tu (id int primary key);
insert into tu values (1);
create table t_upd (id int, b bfile);
create table t_ins (id int, b bfile);
insert into t_upd values (1, bit_to_bfile (X'4141'));
create trigger trg_upd before update on t_upd if new.id < 0 execute reject;
create trigger trg_ins before insert on t_ins if new.id < 0 execute reject;
commit;
update t_upd set b = bit_to_bfile (X'5A5A') where id = 1;
insert into tu values (1);
commit;
select id, bfile_to_bit (b) from t_upd order by id;

evaluate 'Case 10: the BFILE that an INSERT on a table with a trigger wrote survives the failure of the next statement';
insert into t_ins values (1, bit_to_bfile (X'4343'));
insert into tu values (1);
commit;
select id, bfile_to_bit (b) from t_ins order by id;

drop trigger trg_upd, trg_ins;
drop table t, tu, t_upd, t_ins;
commit;

autocommit on;
