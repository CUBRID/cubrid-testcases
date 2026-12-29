/**
 *  This test case verifies CBRD-27609: INSERT, UPDATE, and MERGE on a WITH CHECK OPTION
 *  view whose predicate has a clock function refuse rows that satisfy the predicate.
 *
 *  The client evaluates the CHECK OPTION predicate with the clock of the statement, and
 *  the statement fetched that clock from the server only when its own text had a clock
 *  function. The predicate comes from the view, so UNIX_TIMESTAMP() was NULL and the
 *  other clock functions read an unset value. The clock DEFAULT of a base column that
 *  the view does not expose was evaluated on the client with the same unset clock, and
 *  so was a clock function of a view column expression that the translation inverts
 *  into the inserted value. The fix fetches the clock whenever the translation expands
 *  a view as the target of an INSERT, UPDATE, or MERGE.
 *
 *  The translation did not invert the view column expressions of the ON DUPLICATE KEY
 *  UPDATE assignments of an INSERT into a view: the client stored the assigned value as
 *  is, and the server path failed on an assignment to an expression. The fix inverts them
 *  as it inverts the assignments of an UPDATE.
 *
 *  A view on a REUSE_OID table is not updatable, so the base tables use DONT_REUSE_OID.
 *  The current time changes from run to run, so the cases store values far below it
 *  (small numbers, dates of 2000 and 2001) or far above it (99999999999, dates of 2038
 *  and 2999) and print the stored rows and the error code of a refusal. A DEFAULT of
 *  SYS_DATETIME is printed as its distance from the current time in hours. A value that
 *  a view column of a clock expression stores is printed as its distance from the
 *  expected value, divided by ten minutes in integer arithmetic: 0 when it is right, NULL
 *  or another number when the clock was unset.
 *
 *  Coverage:
 *    Case 1:  INSERT VALUES of rows that satisfy n < UNIX_TIMESTAMP() succeeds
 *    Case 2:  INSERT SELECT of rows that satisfy the predicate succeeds
 *    Case 3:  UPDATE to a value that satisfies the predicate succeeds
 *    Case 4:  MERGE updates and inserts rows that satisfy the predicate
 *    Case 5:  INSERT, INSERT SELECT, UPDATE, and MERGE of a value above the clock fail with an error
 *    Case 6:  a view with CASCADED CHECK OPTION on the clock view checks the same predicate
 *    Case 7:  a prepared INSERT checks the predicate at each execution
 *    Case 8:  a clock function that follows a subquery in a value list is evaluated
 *    Case 9:  an INSERT or UPDATE of the clock view by a trigger action checks the predicate
 *    Case 10: a CHECK OPTION view without a clock function works as before
 *    Case 11: UNIX_TIMESTAMP with an argument and a view without CHECK OPTION work as before
 *    Case 12: a predicate of SYS_DATETIME accepts a past value and fails a future value with an error on INSERT, UPDATE, and MERGE
 *    Case 13: a predicate of CURRENT_DATE accepts a past value and fails a future value with an error
 *    Case 14: a predicate of SYS_TIMESTAMP accepts a past value and fails a future value with an error
 *    Case 15: a predicate of UTC_TIMESTAMP and TZ_OFFSET accepts a past value and fails a future value with an error
 *    Case 16: the client path of INSERT_EXECUTION_MODE(0) fills the SYS_DATETIME DEFAULT of a column that the view hides
 *    Case 17: a CHECK OPTION view fills the SYS_DATETIME DEFAULT of a column that it hides
 *    Case 18: a view column of n + UNIX_TIMESTAMP() stores the inverted value on every INSERT path
 *    Case 19: a view column of dt - SYS_DATETIME stores the inverted value on the client path
 *    Case 20: UPDATE through a NO_MERGE view, which the translation reads as a derived table, checks the clock predicate
 *    Case 21: the ON DUPLICATE KEY UPDATE assignment to a view column of n + 100 stores the inverted value on every path
 *    Case 22: a predicate of UUID(7) accepts a value below the clock and fails a value above it with an error
 */

drop view if exists v_casc, v_unix, v_sub_next, v_sysdt, v_curd, v_systs, v_utc, v_plain, v_uxarg, v_nochk, v_dflt_chk, v_dflt_no, v_inv_chk, v_inv_no, v_inv_dt, v_nm, v_odku_2, v_odku_chk, v_odku_no, v_uuid;
drop table if exists t_base, t_src, t_trg, t_trg_u, t_dflt, t_inv, t_inv_trg, t_inv_dt, t_nm, t_odku, t_odku_src, t_uuid;

create table t_base (id int, n bigint, d date, dt datetime, ts timestamp) dont_reuse_oid;
create table t_src (id int, n bigint);
insert into t_src values (21, 5), (22, 6);

create view v_unix as select id, n from t_base where n is null or n < unix_timestamp() with check option;


evaluate 'Case 1: INSERT VALUES of rows that satisfy n < UNIX_TIMESTAMP() succeeds';
insert into v_unix (id, n) values (1, 5);
insert into v_unix (id, n) values (2, 6), (3, null);
select id, n from t_base order by id;


evaluate 'Case 2: INSERT SELECT of rows that satisfy the predicate succeeds';
insert into v_unix (id, n) select 20, 5 from db_root;
insert into v_unix (id, n) select id, n from t_src;
select id, n from t_base where id between 20 and 29 order by id;


-- Case 3 and Case 4 update rows that they add to the base table first
evaluate 'Case 3: UPDATE to a value that satisfies the predicate succeeds';
insert into t_base (id, n) values (30, 1), (31, 1);
update v_unix set n = 7 where id = 30;
update v_unix set n = n + 10 where id = 31;
select id, n from t_base where id between 30 and 39 order by id;


evaluate 'Case 4: MERGE updates and inserts rows that satisfy the predicate';
insert into t_base (id, n) values (40, 1);
merge into v_unix t using (select 40 as id, 8 as n from db_root) s on (t.id = s.id) when matched then update set t.n = s.n;
merge into v_unix t using (select 41 as id, 9 as n from db_root) s on (t.id = s.id) when not matched then insert (id, n) values (s.id, s.n);
select id, n from t_base where id between 40 and 49 order by id;


evaluate 'Case 5: INSERT, INSERT SELECT, UPDATE, and MERGE of a value above the clock fail with an error';
insert into v_unix (id, n) values (50, 99999999999);
insert into v_unix (id, n) select 51, 99999999999 from db_root;
update v_unix set n = 99999999999 where id = 30;
merge into v_unix t using (select 40 as id, 99999999999 as n from db_root) s on (t.id = s.id) when matched then update set t.n = s.n;
merge into v_unix t using (select 52 as id, 99999999999 as n from db_root) s on (t.id = s.id) when not matched then insert (id, n) values (s.id, s.n);
select id, n from t_base where id in (30, 40) or id between 50 and 59 order by id;
select count(*) from t_base where n > 100;


evaluate 'Case 6: a view with CASCADED CHECK OPTION on the clock view checks the same predicate';
create view v_casc as select id, n from v_unix where id > 0 with cascaded check option;
insert into v_casc (id, n) values (60, 5);
update v_casc set n = 6 where id = 60;
insert into v_casc (id, n) values (61, 99999999999);
select id, n from t_base where id between 60 and 69 order by id;


evaluate 'Case 7: a prepared INSERT checks the predicate at each execution';
prepare st_27609 from 'insert into v_unix (id, n) values (?, ?)';
execute st_27609 using 70, 5;
execute st_27609 using 71, 99999999999;
execute st_27609 using 72, 6;
deallocate prepare st_27609;
select id, n from t_base where id between 70 and 79 order by id;


evaluate 'Case 8: a clock function that follows a subquery in a value list is evaluated';
create view v_sub_next as select id, n from t_base where n not in ((select 0 from db_root), unix_timestamp() + 100) with check option;
insert into v_sub_next (id, n) values (80, 5);
insert into v_sub_next (id, n) values (81, 0);
select id, n from t_base where id between 80 and 89 order by id;


-- the UPDATE trigger changes a row (92) that the case adds to the base table first
evaluate 'Case 9: an INSERT or UPDATE of the clock view by a trigger action checks the predicate';
create table t_trg (id int, n bigint);
create trigger trg_27609 after insert on t_trg execute insert into v_unix (id, n) values (obj.id, obj.n);
insert into t_trg values (90, 5);
insert into t_trg values (91, 99999999999);
create table t_trg_u (id int, n bigint);
create trigger trg_27609_upd after insert on t_trg_u execute update v_unix set n = obj.n where id = obj.id;
insert into t_base (id, n) values (92, 1);
insert into t_trg_u values (92, 7);
insert into t_trg_u values (92, 99999999999);
select id, n from t_trg order by id;
select id, n from t_trg_u order by id;
select id, n from t_base where id between 90 and 99 order by id;


evaluate 'Case 10: a CHECK OPTION view without a clock function works as before';
create view v_plain as select id, n from t_base where n < 100 with check option;
insert into v_plain (id, n) values (160, 5);
update v_plain set n = 6 where id = 160;
insert into v_plain (id, n) values (161, 500);
update v_plain set n = 600 where id = 160;
select id, n from t_base where id between 160 and 169 order by id;


evaluate 'Case 11: UNIX_TIMESTAMP with an argument and a view without CHECK OPTION work as before';
create view v_uxarg as select id, n from t_base where n < unix_timestamp(timestamp '2001-01-01 00:00:00') with check option;
create view v_nochk as select id, n from t_base where n < unix_timestamp();
insert into v_uxarg (id, n) values (170, 5);
insert into v_uxarg (id, n) values (171, 99999999999);
insert into v_nochk (id, n) values (172, 99999999999);
select id, n from t_base where id between 170 and 179 order by id;
select id, n from v_unix where id between 170 and 179 order by id;


evaluate 'Case 12: a predicate of SYS_DATETIME accepts a past value and fails a future value with an error on INSERT, UPDATE, and MERGE';
create view v_sysdt as select id, dt from t_base where dt < sys_datetime with check option;
insert into v_sysdt (id, dt) values (100, datetime '2000-01-01 00:00:00');
insert into v_sysdt (id, dt) select 101, datetime '2000-01-02 00:00:00' from db_root;
update v_sysdt set dt = datetime '2001-01-01 00:00:00' where id = 100;
merge into v_sysdt t using (select 101 as id, datetime '2000-02-01 00:00:00' as dt from db_root) s on (t.id = s.id) when matched then update set t.dt = s.dt;
merge into v_sysdt t using (select 103 as id, datetime '2000-03-01 00:00:00' as dt from db_root) s on (t.id = s.id) when not matched then insert (id, dt) values (s.id, s.dt);
insert into v_sysdt (id, dt) values (102, datetime '2999-01-01 00:00:00');
update v_sysdt set dt = datetime '2999-01-01 00:00:00' where id = 101;
merge into v_sysdt t using (select 100 as id, datetime '2999-01-01 00:00:00' as dt from db_root) s on (t.id = s.id) when matched then update set t.dt = s.dt;
merge into v_sysdt t using (select 104 as id, datetime '2999-01-01 00:00:00' as dt from db_root) s on (t.id = s.id) when not matched then insert (id, dt) values (s.id, s.dt);
select id, dt from t_base where id between 100 and 109 order by id;


evaluate 'Case 13: a predicate of CURRENT_DATE accepts a past value and fails a future value with an error';
create view v_curd as select id, d from t_base where d < current_date with check option;
insert into v_curd (id, d) values (110, date '2000-01-01');
update v_curd set d = date '2001-01-01' where id = 110;
insert into v_curd (id, d) values (111, date '2999-01-01');
update v_curd set d = date '2999-01-01' where id = 110;
select id, d from t_base where id between 110 and 119 order by id;


evaluate 'Case 14: a predicate of SYS_TIMESTAMP accepts a past value and fails a future value with an error';
create view v_systs as select id, ts from t_base where ts < sys_timestamp with check option;
insert into v_systs (id, ts) values (120, timestamp '2000-01-01 00:00:00');
update v_systs set ts = timestamp '2001-01-01 00:00:00' where id = 120;
insert into v_systs (id, ts) values (121, timestamp '2038-01-18 00:00:00');
update v_systs set ts = timestamp '2038-01-18 00:00:00' where id = 120;
select id, ts from t_base where id between 120 and 129 order by id;


evaluate 'Case 15: a predicate of UTC_TIMESTAMP and TZ_OFFSET accepts a past value and fails a future value with an error';
create view v_utc as select id, dt from t_base where dt < utc_timestamp() and tz_offset('Asia/Seoul') = '+09:00' with check option;
insert into v_utc (id, dt) values (130, datetime '2000-01-01 00:00:00');
update v_utc set dt = datetime '2001-01-01 00:00:00' where id = 130;
insert into v_utc (id, dt) values (131, datetime '2999-01-01 00:00:00');
select id, dt from t_base where id between 130 and 139 order by id;


create table t_dflt (id int, dt datetime default sys_datetime, n bigint) dont_reuse_oid;
create view v_dflt_no as select id, n from t_dflt where n < 100;
create view v_dflt_chk as select id, n from t_dflt where n < 100 with check option;

evaluate 'Case 16: the client path of INSERT_EXECUTION_MODE(0) fills the SYS_DATETIME DEFAULT of a column that the view hides';
insert /*+ insert_execution_mode(0) */ into v_dflt_no (id, n) values (1, 5);
insert into v_dflt_no (id, n) values (2, 6);
select id, n, floor((unix_timestamp() - unix_timestamp(dt)) / 3600) as hours_ago from t_dflt order by id;


evaluate 'Case 17: a CHECK OPTION view fills the SYS_DATETIME DEFAULT of a column that it hides';
insert into v_dflt_chk (id, n) values (10, 5);
insert into v_dflt_chk (id, n) select 11, 6 from db_root;
merge into v_dflt_chk t using (select 12 as id, 7 as n from db_root) s on (t.id = s.id) when not matched then insert (id, n) values (s.id, s.n);
insert into v_dflt_chk (id, n) values (13, 500);
select id, n, floor((unix_timestamp() - unix_timestamp(dt)) / 3600) as hours_ago from t_dflt where id >= 10 order by id;


create table t_inv (id int primary key, n bigint) dont_reuse_oid;
create view v_inv_chk as select id, n + unix_timestamp() as x from t_inv where id > 0 with check option;
create view v_inv_no as select id, n + unix_timestamp() as x from t_inv where id > 0;
create table t_inv_trg (id int);
create trigger trg_27609_inv after insert on t_inv_trg execute insert into v_inv_chk (id, x) values (obj.id, 2000000000);
-- the rows that the UPDATE (9) and the duplicate key arm (10) change
insert into t_inv values (9, 0), (10, 0);

-- x = 2000000000 stores n = 2000000000 - UNIX_TIMESTAMP(), so n + UNIX_TIMESTAMP() is near 2000000000 when it is read
evaluate 'Case 18: a view column of n + UNIX_TIMESTAMP() stores the inverted value on every INSERT path';
insert into v_inv_chk (id, x) values (1, 2000000000);
insert /*+ insert_execution_mode(0) */ into v_inv_no (id, x) values (2, 2000000000);
insert into v_inv_no (id, x) values (3, 2000000000);
insert into v_inv_chk (id, x) select 4, 2000000000 from db_root;
merge into v_inv_chk t using (select 5 as id from db_root) s on (t.id = s.id) when not matched then insert (id, x) values (s.id, 2000000000);
insert into v_inv_chk (id, x) values (6, 2000000000) on duplicate key update x = 1;
insert into v_inv_chk (id, x) values (10, 1) on duplicate key update x = 2000000000;
replace into v_inv_chk (id, x) values (7, 2000000000);
insert into t_inv_trg values (8);
update v_inv_chk set x = 2000000000 where id = 9;
select id, (n + unix_timestamp() - 2000000000) / 600 as drift_10min from t_inv order by id;


create table t_inv_dt (id int, dt datetime) dont_reuse_oid;
create view v_inv_dt as select id, dt - sys_datetime as x from t_inv_dt where id > 0 with check option;

-- x = 1000 stores dt = SYS_DATETIME + 1000 milliseconds
evaluate 'Case 19: a view column of dt - SYS_DATETIME stores the inverted value on the client path';
insert into v_inv_dt (id, x) values (1, 1000);
select id, (sys_datetime - dt + 1000) / 600000 as drift_10min from t_inv_dt order by id;


create table t_nm (id int, n bigint) dont_reuse_oid;
create view v_nm as select /*+ no_merge */ id, n from t_nm where n < unix_timestamp() with check option;
insert into t_nm values (1, 1), (2, 1);

evaluate 'Case 20: UPDATE through a NO_MERGE view, which the translation reads as a derived table, checks the clock predicate';
update v_nm set n = 5 where id = 1;
update v_nm set n = 99999999999 where id = 2;
select id, n from t_nm order by id;


create table t_odku (id int primary key, n bigint) dont_reuse_oid;
create table t_odku_src (id int, v bigint);
create view v_odku_chk as select id, n + 100 as x from t_odku where id > 0 with check option;
create view v_odku_no as select id, n + 100 as x from t_odku where id > 0;
create view v_odku_2 as select id, x * 2 as y from v_odku_no;
insert into t_odku values (1, 0), (2, 0), (3, 0), (4, 0), (5, 0), (6, 0);
insert into t_odku_src values (4, 2000);

-- x = 1000 stores n = 900; the CHECK OPTION view and the hint run on the client, the view without CHECK OPTION on the server
evaluate 'Case 21: the ON DUPLICATE KEY UPDATE assignment to a view column of n + 100 stores the inverted value on every path';
insert into v_odku_chk (id, x) values (1, 1) on duplicate key update x = 1000;
insert into v_odku_no (id, x) values (2, 1) on duplicate key update x = 1000;
insert /*+ insert_execution_mode(0) */ into v_odku_no (id, x) values (3, 1) on duplicate key update x = 1000;
insert into v_odku_no (id, x) select id, v from t_odku_src on duplicate key update x = t_odku_src.v + 1;
insert into v_odku_no (id, x) values (5, 1) on duplicate key update x = x + 50;
insert into v_odku_2 (id, y) values (6, 1) on duplicate key update y = 3000;
select id, n from t_odku order by id;


create table t_uuid (id int, b bit varying(128)) dont_reuse_oid;
create view v_uuid as select id, b from t_uuid where b is null or b < uuid(7) with check option;

-- a UUID(7) value starts with the current time in milliseconds, so a first byte of 0 is below it and all one bits above it
evaluate 'Case 22: a predicate of UUID(7) accepts a value below the clock and fails a value above it with an error';
insert into v_uuid (id, b) values (1, X'00');
update v_uuid set b = X'0001' where id = 1;
insert into v_uuid (id, b) values (2, X'ffffffffffffffffffffffffffffffff');
update v_uuid set b = X'ffffffffffffffffffffffffffffffff' where id = 1;
select id, b from t_uuid order by id;


drop trigger trg_27609;
drop trigger trg_27609_upd;
drop trigger trg_27609_inv;
drop view v_casc, v_unix, v_sub_next, v_sysdt, v_curd, v_systs, v_utc, v_plain, v_uxarg, v_nochk, v_dflt_chk, v_dflt_no, v_inv_chk, v_inv_no, v_inv_dt, v_nm, v_odku_2, v_odku_chk, v_odku_no, v_uuid;
drop table t_base, t_src, t_trg, t_trg_u, t_dflt, t_inv, t_inv_trg, t_inv_dt, t_nm, t_odku, t_odku_src, t_uuid;
