/**
 *  This test case verifies CBRD-28004: the server stopped on an assertion when it read the object of a label whose heap page another file had taken
 *
 *  A label keeps the OID of a row, and the CAS keeps the label after the row and its table are gone.
 *  TRUNCATE destroys the heap file of a table created under create_table_reuseoid=no, and a file created later may take its pages.
 *  Whether it does depends on the state of the database: the pages may stay free. The server stopped on an assertion either way.
 *  The fix checks an OID that a client sends before the server reads it - its page must be a heap page that the heap file of its
 *  class owns - and reports an object that fails the check as missing. A label whose object is missing is not defined, error -494.
 *  When the server stops, the driver connects to another CAS, which has no label, so the label of the truncated row reads as not
 *  defined too. Case 5 then reads the label of a live row, which only the CAS that kept running still has.
 *
 *  Coverage:
 *    Case 1:  a label of a live row reads the row, and UPDATE OBJECT through it changes the row
 *    Case 2:  a label of a deleted row is not defined
 *    Case 3:  a label of a row of a dropped table is not defined
 *    Case 4:  inside the transaction of a TRUNCATE the label of a truncated row is not defined, and after its ROLLBACK the label reads the row
 *    Case 5:  after TRUNCATE and new index files, the label of a truncated row is not defined, and the label of a live row still reads its row
 *    Case 6:  UPDATE OBJECT through the label of Case 5 fails and changes no row
 *    Case 7:  the tables still answer after Case 5 and Case 6
 */
-- the labels live in the CAS, so every statement of the file must reach the same CAS
--+ holdcas on;
set system parameters 'create_table_reuseoid=no';
set system parameters 'group_concat_max_len=40000';

drop table if exists t_live, t_del, t_drop, t_back, t_trunc, t_key, t_num;

create table t_num (i int);
insert into t_num select rownum from db_class a, db_class b limit 24;
create table t_live (a int, b varchar(10));
create table t_del (a int);
create table t_drop (a int);
create table t_back (a int);
create table t_trunc (a int);
-- t_key gets its heap page and its first index before the TRUNCATE of Case 5: a heap created after it could take the freed pages,
-- and the label would then name a row of that heap
create table t_key (a int, s varchar(4000));
create index i_key_s on t_key (s);
insert into t_key values (0, 'x');

insert into t_live values (1, 'one') into :lb_live;
insert into t_del values (2) into :lb_del;
insert into t_drop values (3) into :lb_drop;
insert into t_back values (4) into :lb_back;
insert into t_trunc values (5) into :lb_trunc;

evaluate 'Case 1: a label of a live row reads the row, and UPDATE OBJECT through it changes the row';
select lb_live.a, lb_live.b;
update object :lb_live set a = 10;
select lb_live.a, lb_live.b;
select a, b from t_live order by a;

evaluate 'Case 2: a label of a deleted row is not defined; result = Error -494';
delete from t_del;
select lb_del.a;

evaluate 'Case 3: a label of a row of a dropped table is not defined; result = Error -494';
drop table t_drop;
select lb_drop.a;

evaluate 'Case 4: the label of a truncated row is not defined inside the transaction of the TRUNCATE and reads the row after its ROLLBACK';
autocommit off;
truncate t_back;
select lb_back.a;
rollback;
select lb_back.a;
select a from t_back order by a;
commit;
autocommit on;

evaluate 'Case 5: after TRUNCATE and new index files, the label of a truncated row is not defined; result = Error -494. The label of a live row still reads its row';
truncate t_trunc;
-- one key of 3,072 bytes that does not compress: it is longer than a key that fits in an index page (16K page), so the insert creates
-- the overflow key file of i_key_s, and i_key_a is one more new file. A new file may take the pages that the TRUNCATE freed.
insert into t_key select 1, group_concat (sha2 (i, 512) order by 1 separator '') from t_num;
create index i_key_a on t_key (a);
select lb_trunc.a;
-- the server and the CAS kept running: a CAS that the driver reached after a stop has no label, and this would be Error -494
select lb_live.a, lb_live.b;

evaluate 'Case 6: UPDATE OBJECT through the label of Case 5 fails and changes no row';
update object :lb_trunc set a = 50;
select count (*) from t_trunc;

evaluate 'Case 7: the tables still answer after Case 5 and Case 6';
insert into t_trunc values (6);
select a from t_trunc order by a;
select a, length (s) from t_key order by a;

-- give each label a value that is no object, so that the CAS keeps no OID of this file
select 0 into :lb_live from db_root;
select 0 into :lb_del from db_root;
select 0 into :lb_drop from db_root;
select 0 into :lb_back from db_root;
select 0 into :lb_trunc from db_root;

drop table t_live, t_del, t_back, t_trunc, t_key, t_num;
set system parameters 'group_concat_max_len=default';
set system parameters 'create_table_reuseoid=default';
--+ holdcas off;
