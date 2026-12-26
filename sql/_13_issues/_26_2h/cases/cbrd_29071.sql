/**
 *  This test case verifies CBRD-29071: a LOB of a row inserted in the same transaction cannot be read after an UPDATE of it is rolled back
 *
 *  An UPDATE that writes back the LOB of a row that the same transaction inserted moves the LOB file to a new name.
 *  Before the fix, a savepoint or statement rollback restored the row but not the name of the file, so the row
 *  pointed to a file that did not exist. Each case rolls back such an UPDATE, commits, and reads the LOB values.
 *
 *  Coverage:
 *    Case 1:  ROLLBACK TO SAVEPOINT keeps the BFILE and CFILE values, an empty LOB and a NULL included
 *    Case 2:  an UPDATE that fails on a unique key keeps the BFILE and CFILE values
 *    Case 3:  rollbacks to an inner and then to an outer savepoint keep the BFILE and CFILE values
 *    Case 4:  ROLLBACK TO SAVEPOINT keeps the values of a table with an UPDATE trigger
 *    Case 5:  an UPDATE that fails on a unique key keeps the values of a table with an UPDATE trigger
 *    Case 6:  ROLLBACK TO SAVEPOINT keeps the values that MERGE and ON DUPLICATE KEY UPDATE wrote back
 */

drop table if exists t_lob, t_trg, t_log;

autocommit off;

create table t_lob (id int primary key, b bfile, c cfile);
insert into t_lob values (1, bit_to_bfile (X'4141'), char_to_cfile ('one'));
insert into t_lob values (2, bit_to_bfile (X'4242'), char_to_cfile ('two'));
insert into t_lob values (3, bit_to_bfile (X''), char_to_cfile (''));
insert into t_lob values (4, null, null);
commit;

-- INSERT ... SELECT copies the files, so that the transaction owns the files of the new rows
evaluate 'Case 1: ROLLBACK TO SAVEPOINT keeps the BFILE and CFILE values, an empty LOB and a NULL included';
insert into t_lob select id + 10, b, c from t_lob where id <= 4;
savepoint s1;
update t_lob set b = b, c = c where id > 10;
select id, bfile_to_bit (b), cfile_to_char (c) from t_lob where id > 10 order by id;
rollback to savepoint s1;
select id, bfile_to_bit (b), cfile_to_char (c) from t_lob where id > 10 order by id;
commit;
select id, bfile_to_bit (b), cfile_to_char (c) from t_lob where id > 10 order by id;

evaluate 'Case 2: an UPDATE that fails on a unique key keeps the BFILE and CFILE values; the UPDATE prints an error';
insert into t_lob select id + 20, b, c from t_lob where id <= 2;
-- The answer has Error:-975 because CTP runs with ha_mode=yes, and with HA the unique key check of a multi-row UPDATE
-- reports ER_REPL_MULTI_UPDATE_UNIQUE_VIOLATION. Without HA the same UPDATE reports the unique key violation, Error:-670.
update t_lob set id = id - 20, b = b, c = c where id > 20;
commit;
select id, bfile_to_bit (b), cfile_to_char (c) from t_lob where id > 20 order by id;

evaluate 'Case 3: rollbacks to an inner and then to an outer savepoint keep the BFILE and CFILE values';
insert into t_lob select id + 30, b, c from t_lob where id <= 2;
savepoint s1;
update t_lob set b = b, c = c where id > 30;
savepoint s2;
update t_lob set b = b, c = c where id > 30;
rollback to savepoint s2;
select id, bfile_to_bit (b), cfile_to_char (c) from t_lob where id > 30 order by id;
rollback to savepoint s1;
commit;
select id, bfile_to_bit (b), cfile_to_char (c) from t_lob where id > 30 order by id;

-- With an UPDATE trigger, the client runs the UPDATE and renames the files
create table t_log (id int);
create table t_trg (id int primary key, b bfile, c cfile);
create trigger trg_t_trg after update on t_trg execute insert into t_log values (obj.id);
insert into t_trg select id, b, c from t_lob where id <= 2;
commit;

evaluate 'Case 4: ROLLBACK TO SAVEPOINT keeps the values of a table with an UPDATE trigger';
insert into t_trg select id + 10, b, c from t_trg where id <= 2;
savepoint s1;
update t_trg set b = b, c = c where id > 10;
update t_trg set b = b, c = c where id > 10;
select id from t_log order by id;
rollback to savepoint s1;
commit;
select id, bfile_to_bit (b), cfile_to_char (c) from t_trg where id > 10 order by id;

evaluate 'Case 5: an UPDATE that fails on a unique key keeps the values of a table with an UPDATE trigger; the UPDATE prints an error';
insert into t_trg select id + 20, b, c from t_trg where id <= 2;
-- As in Case 2, the answer has Error:-975 only because CTP runs with ha_mode=yes. Without HA the error is Error:-670.
update t_trg set id = id - 20, b = b, c = c where id > 20;
commit;
select id, bfile_to_bit (b), cfile_to_char (c) from t_trg where id > 20 order by id;

evaluate 'Case 6: ROLLBACK TO SAVEPOINT keeps the values that MERGE and ON DUPLICATE KEY UPDATE wrote back';
insert into t_lob select id + 60, b, c from t_lob where id <= 2;
savepoint s1;
merge into t_lob t using (select 61 as id from db_root) s on (t.id = s.id) when matched then update set t.b = t.b, t.c = t.c;
insert into t_lob values (62, null, null) on duplicate key update b = b, c = c;
rollback to savepoint s1;
commit;
select id, bfile_to_bit (b), cfile_to_char (c) from t_lob where id > 60 order by id;

drop table t_lob, t_trg, t_log;
commit;
autocommit on;
