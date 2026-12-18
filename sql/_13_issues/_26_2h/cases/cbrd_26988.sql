/**
 *  This test case verifies CBRD-26988: INSERT through a view keeps the DEFAULT
 *  that the base column had when the view was created.
 *
 *  CREATE VIEW copied the DEFAULT and the ON UPDATE of each base column into the
 *  view attribute, so an INSERT through the view kept the old value after the
 *  base table was created again or its DEFAULT was altered. A view attribute whose
 *  copy was NULL gave the DEFAULT of the base table to an omitted column, but NULL
 *  to the DEFAULT keyword, to UPDATE SET col = DEFAULT and to DEFAULT(col).
 *  The fix removes the copy. A view attribute without a DEFAULT of its own now
 *  takes the DEFAULT that the base column has when the statement runs, and a
 *  DEFAULT written on a view stays, also for a view defined on that view.
 *  A DEFAULT that a view column takes from below goes in as a value of the view column,
 *  and of each view column on its way up.
 *  CREATE TABLE ... AS SELECT from a view gives a new column the DEFAULT and the ON UPDATE
 *  that the view column takes from the column it selects.
 *
 *  A view on a REUSE_OID table is not updatable, so the base tables use DONT_REUSE_OID.
 *  Time and user DEFAULTs print as derived values, not as the values themselves.
 *  Case 17 is last because it stopped the client of a debug build before the fix.
 *
 *  Coverage:
 *    Case 1:  the base table is dropped and created again with another DEFAULT - an omitted column takes the new one
 *    Case 2:  every form that uses the DEFAULT takes the DEFAULT that the base column has now
 *    Case 3:  ALTER ... SET DEFAULT on the base column changes the DEFAULT of the view
 *    Case 4:  expression DEFAULTs altered on the base table are taken through the view
 *    Case 5:  a DEFAULT written on the view stays after the base DEFAULT changes
 *    Case 6:  a view on a view takes the DEFAULT of the view under it, or that of the base table
 *    Case 7:  an INSERT that the client runs because the base table has a trigger
 *    Case 8:  db_attribute shows no DEFAULT for a view attribute without its own
 *    Case 9:  UPDATE through the view still sets the ON UPDATE column of the base table
 *    Case 10: a DEFAULT taken from the view below goes in as a value of the view column, in every form
 *    Case 11: a view column of another type than its base column takes the DEFAULT as a value of its type
 *    Case 12: a DEFAULT goes in as a value of each view on its way up
 *    Case 13: CREATE TABLE ... AS SELECT from a view takes the DEFAULT that the view column takes
 *    Case 14: a PL/CSQL procedure with a quoted view name runs ON DUPLICATE KEY UPDATE on the view
 *    Case 15: a view of several queries takes the DEFAULT of its leftmost query
 *    Case 16: DEFAULT(col) of a view on a view after the view in the middle changes
 *    Case 17: a time DEFAULT of a base column that the view leaves out, with a trigger on the base table
 */

drop view if exists v_re, v_t, v_ex, v_own, v_up, v_mid, v_top, v_tr, v_ou, v_c1, v_c2, v_c1t, v_c2t, v_x1, v_x2, v_n, v_w, v_x, v_na, v_nb, v_nc, v_nd, v_ne, v_nf, v_wa, v_wb, v_xa, v_xb, v_la, v_lb, v_cs, v_cso, v_cy, v_cz, v_cd, v_pk, v_ua, v_ub, v_uc, v_ud, v_hid, v_hid2, v_pc2, v_pc;
drop table if exists t_re, t_t, t_ex, t_own, t_tr, t_tr_log, t_ou, t_c, t_ct, t_ct_log, t_n, t_w, t_x, t_nn, t_ww, t_xx, t_ll, t_cs, c_cs, c_cso, c_cn, c_cx, t_cy, c_cy, c_cz, c_cd, t_pk, t_pk_src, t_u1, t_u2, c_ua, t_hid, t_hid_log, t_pc;


evaluate 'Case 1: the base table is dropped and created again with another DEFAULT - an omitted column takes the new one';
create table t_re (a int default 15, b int) dont_reuse_oid;
create view v_re as select * from t_re;
insert into v_re (b) values (0), (1);
select a, b from v_re order by b;
drop table t_re;
create table t_re (a int default 20, b int) dont_reuse_oid;
insert into v_re (b) values (0), (1);
select a, b from v_re order by b;


evaluate 'Case 2: every form that uses the DEFAULT takes the DEFAULT that the base column has now';
create table t_t (a int default 15, b int) dont_reuse_oid;
create view v_t as select * from t_t;
drop table t_t;
create table t_t (a int default 20, b int) dont_reuse_oid;
insert into v_t (b) values (1), (2);
insert into v_t (b) values (3);
insert into v_t (b) values (default);
insert into v_t default values;
insert into v_t values default;
insert into v_t (a, b) values (default, 4);
insert into v_t (a, b) values (default (a), 5);
insert into v_t (b) select 6 from db_root;
insert into v_t (b) select 7 from db_root union all select 8 from db_root;
select a, b from t_t order by b, a;
delete from t_t;
insert into t_t values (1, 9), (2, 10);
update v_t set a = default where b = 9;
select a, b from t_t order by b;
select default (a) from v_t order by 1;
-- a column without any DEFAULT stays NULL
select default (b) from v_t order by 1;


evaluate 'Case 3: ALTER ... SET DEFAULT on the base column changes the DEFAULT of the view';
-- Case 3 uses v_t and t_t of Case 2, whose base DEFAULT is now 20
delete from t_t;
insert into v_t (b) values (1);
alter table t_t alter column a set default 30;
insert into v_t (b) values (2);
insert into v_t (a, b) values (default, 3);
insert into v_t (b) select 4 from db_root;
insert into t_t values (1, 5);
update v_t set a = default where b = 5;
select a, b from t_t order by b;
select default (a) from v_t order by 1;


evaluate 'Case 4: expression DEFAULTs altered on the base table are taken through the view';
create table t_ex (u varchar(64) default 'old', w varchar(64) default user, ts datetime, b int) dont_reuse_oid;
create view v_ex as select * from t_ex;
alter table t_ex alter column u set default user;
alter table t_ex alter column w set default 'new';
alter table t_ex alter column ts set default sysdatetime;
insert into v_ex (b) values (1);
insert into v_ex (u, w, ts, b) values (default, default, default, 2);
insert into v_ex default values;
insert into v_ex (b) select 3 from db_root;
insert into t_ex values ('x', 'y', null, 4);
update v_ex set u = default, w = default, ts = default where b = 4;
select b, u = user, w, ts is not null from t_ex order by b;


evaluate 'Case 5: a DEFAULT written on the view stays after the base DEFAULT changes';
create table t_own (a int default 15, b int) dont_reuse_oid;
create view v_own (a int default 99, b int) as select a, b from t_own;
alter table t_own alter column a set default 20;
insert into v_own (b) values (1);
insert into v_own (a, b) values (default, 2);
insert into v_own default values;
insert into v_own (b) select 3 from db_root;
-- the base table itself takes its own DEFAULT
insert into t_own (b) values (4);
insert into t_own values (1, 5);
update v_own set a = default where b = 5;
select a, b from t_own order by b, a;
select default (a) from v_own order by 1;


evaluate 'Case 6: a view on a view takes the DEFAULT of the view under it, or that of the base table';
-- v_up is on v_own of Case 5, v_top is on v_mid on v_t of Case 3, and no view under v_top has a DEFAULT
create view v_up as select * from v_own;
create view v_mid as select * from v_t;
create view v_top as select * from v_mid;
delete from t_own;
insert into v_up (b) values (1);
insert into v_up (a, b) values (default, 2);
insert into v_up default values;
insert into v_up (b) select 3 from db_root;
select a, b from t_own order by b, a;
select default (a) from v_up order by 1;
delete from t_t;
insert into v_top (b) values (1);
insert into v_top (a, b) values (default, 2);
insert into v_top (b) select 3 from db_root;
select a, b from t_t order by b;
select default (a) from v_top order by 1;
-- the view under v_up gets another DEFAULT
create or replace view v_own (a int default 77, b int) as select a, b from t_own;
delete from t_own;
insert into v_up (b) values (1);
insert into v_up (a, b) values (default, 2);
select a, b from t_own order by b;


evaluate 'Case 7: an INSERT that the client runs because the base table has a trigger';
create table t_tr (a int default 15, ts datetime default sysdatetime, b int) dont_reuse_oid;
create table t_tr_log (n int);
create view v_tr as select * from t_tr;
create trigger tr_t_tr after insert on t_tr execute insert into t_tr_log values (obj.b);
alter table t_tr alter column a set default 20;
insert into v_tr (b) values (1);
insert into v_tr (a, ts, b) values (default, default, 2);
insert into v_tr (b) select 3 from db_root;
select a, ts is not null, b from t_tr order by b;
select n from t_tr_log order by n;


evaluate 'Case 8: db_attribute shows no DEFAULT for a view attribute without its own';
select class_name, attr_name, default_value from db_attribute
 where class_name in ('v_t', 'v_ex', 'v_own', 't_t') and attr_name in ('a', 'ts')
 order by class_name, attr_name;


evaluate 'Case 9: UPDATE through the view still sets the ON UPDATE column of the base table';
create table t_ou (a int, ts datetime default datetime '2000-01-01 00:00:00' on update current_datetime) dont_reuse_oid;
create view v_ou as select * from t_ou;
insert into v_ou (a) values (1), (2);
update v_ou set a = 3 where a = 2;
select a, ts > datetime '2001-01-01 00:00:00' from t_ou order by a;
select class_name, attr_name, default_value from db_attribute
 where class_name in ('v_ou', 't_ou') and attr_name = 'ts'
 order by class_name;


evaluate 'Case 10: a DEFAULT taken from the view below goes in as a value of the view column, in every form';
-- v_c2.a is an INT over a VARCHAR, so the DEFAULT '012' of v_c1 goes in as 12 and is stored as '12'
create table t_c (a varchar(10), b int) dont_reuse_oid;
create view v_c1 (a varchar(10) default '012', b int) as select a, b from t_c;
create view v_c2 as select cast (a as int) a, b from v_c1;
insert into v_c2 (b) values (1);
insert into v_c2 (a, b) values (default, 2);
insert into v_c2 (b) select 3 from db_root;
insert into v_c2 (b) select 4 from db_root union all select 5 from db_root;
select a, b from t_c order by b;
-- the same through an INSERT that the client runs
create table t_ct (a varchar(10), b int) dont_reuse_oid;
create table t_ct_log (n int);
create view v_c1t (a varchar(10) default '012', b int) as select a, b from t_ct;
create view v_c2t as select cast (a as int) a, b from v_c1t;
create trigger tr_t_ct after insert on t_ct execute insert into t_ct_log values (obj.b);
insert into v_c2t (b) values (1);
insert into v_c2t (b) select 2 from db_root;
select a, b from t_ct order by b;
select n from t_ct_log order by n;
-- 'abc' is no INT, so the DEFAULT fails as the value itself would
create view v_x1 (a varchar(10) default 'abc', b int) as select a, b from t_c;
create view v_x2 as select cast (a as int) a, b from v_x1;
insert into v_x2 (b) values (6);
insert into v_x2 (b) select 7 from db_root;
select count(*) from t_c where b in (6, 7);


evaluate 'Case 11: a view column of another type than its base column takes the DEFAULT as a value of its type';
-- v_n.a is NUMERIC(5,1) over a NUMERIC(5,2) DEFAULT 1.23, so every form through the view gives 1.2
create table t_n (a numeric(5,2) default 1.23, b int) dont_reuse_oid;
create view v_n (a numeric(5,1), b int) as select a, b from t_n;
insert into v_n (b) values (1);
insert into v_n (b) select 2 from db_root;
insert into v_n (a, b) values (default, 3);
insert into t_n values (9.99, 4);
update v_n set a = default where b = 4;
-- the base table itself takes its own
insert into t_n (b) values (5);
select a, b from t_n order by b;
select default (a) from v_n where b = 4;
-- v_w.a is an INT over a VARCHAR DEFAULT '012', so a column left out goes in as 12
create table t_w (a varchar(10) default '012', b int) dont_reuse_oid;
create view v_w (a int, b int) as select a, b from t_w;
insert into v_w (b) values (1);
insert into v_w (b) select 2 from db_root;
select a, b from t_w order by b;
-- 'abc' is no INT, so a column left out fails as the value itself would
create table t_x (a varchar(10) default 'abc', b int) dont_reuse_oid;
create view v_x (a int, b int) as select a, b from t_x;
insert into v_x (b) values (1);
insert into v_x (b) select 2 from db_root;
insert into v_x values (3, 3);
select a, b from t_x order by b;


evaluate 'Case 12: a DEFAULT goes in as a value of each view on its way up';
-- v_na narrows the NUMERIC(5,2) DEFAULT 1.23 to (5,1) and v_nb widens it again, so every form through v_nb gives 1.2
create table t_nn (a numeric(5,2) default 1.23, b int) dont_reuse_oid;
create view v_na (a numeric(5,1), b int) as select a, b from t_nn;
create view v_nb (a numeric(5,2), b int) as select a, b from v_na;
create view v_nc as select cast (a as numeric(5,2)) a, b from v_na;
insert into v_nb (b) values (1);
insert into v_nb (b) select 2 from db_root;
insert into v_nb (a, b) values (default, 3);
insert into t_nn values (9.99, 4);
update v_nb set a = default where b = 4;
insert into v_nc (b) values (5);
-- the DEFAULT 9.87 written on v_nd goes through the narrower v_ne
create view v_nd (a numeric(5,2) default 9.87, b int) as select a, b from t_nn;
create view v_ne (a numeric(5,1), b int) as select a, b from v_nd;
create view v_nf (a numeric(5,2), b int) as select a, b from v_ne;
insert into v_nf (b) values (6);
select a, b from t_nn order by b;
select default (a) from v_nb where b = 4;
select default (a) from v_nc where b = 4;
select default (a) from v_nf where b = 4;
-- '012' is 12 as an INT and '12' again as a VARCHAR
create table t_ww (a varchar(10) default '012', b int) dont_reuse_oid;
create view v_wa (a int, b int) as select a, b from t_ww;
create view v_wb (a varchar(10), b int) as select a, b from v_wa;
insert into v_wb (b) values (1);
insert into v_wb (b) select 2 from db_root;
select a, b from t_ww order by b;
-- 'abc' is no INT, so the view on the way fails it as it would fail the value itself
create table t_xx (a varchar(10) default 'abc', b int) dont_reuse_oid;
create view v_xa (a int, b int) as select a, b from t_xx;
create view v_xb (a varchar(10), b int) as select a, b from v_xa;
insert into v_xb (b) values (1);
insert into v_xb (b) select 2 from db_root;
insert into v_xb values ('5', 3);
select a, b from t_xx order by b;
-- the SET DEFAULT {1, 2} goes in as a SEQUENCE of v_la and a MULTISET of v_lb, and is {1, 2} in every form
create table t_ll (s set of int default {1, 2}, b int) dont_reuse_oid;
create view v_la (s sequence of int, b int) as select s, b from t_ll;
create view v_lb (s multiset of int, b int) as select s, b from v_la;
insert into v_lb (b) values (1);
insert into v_lb (b) select 2 from db_root;
insert into v_lb (s, b) values (default, 3);
select s, b from t_ll order by b;
select default (s) from v_lb where b = 1;


evaluate 'Case 13: CREATE TABLE ... AS SELECT from a view takes the DEFAULT that the view column takes';
-- the DEFAULT of t_cs is 20 when c_cs is created, not the 10 it had when v_cs was created,
-- and the ON UPDATE comes from t_cs as well
create table t_cs (a int default 10, b int, u datetime default sysdatetime on update sysdatetime) dont_reuse_oid;
create view v_cs as select * from t_cs;
create view v_cso (a int default 77, b int, u datetime) as select * from t_cs;
alter table t_cs alter column a set default 20;
create table c_cs as select * from v_cs;
create table c_cso as select * from v_cso;
-- the DEFAULT 1.23 of Case 12 goes through the narrower v_na
create table c_cn as select * from v_nb where 0 = 1;
show columns in c_cs;
show columns in c_cso;
show columns in c_cn;
insert into c_cs (b) values (1);
insert into c_cn (b) values (1);
select a, b, u is not null from c_cs;
select a, b from c_cn;
-- 'abc' of Case 12 is no INT, so the table is not created
create table c_cx as select * from v_xb where 0 = 1;
select count(*) from db_class where class_name = 'c_cx';
-- an expression DEFAULT or ON UPDATE that a view column takes has to suit the column, as in CREATE TABLE:
-- SYS_DATETIME suits the DATE column of v_cd, not the VARCHAR column of v_cy or v_cz, so c_cy and c_cz are not created
create table t_cy (d datetime, u datetime on update sysdatetime, b int) dont_reuse_oid;
create view v_cy (d varchar(40), b int) as select d, b from t_cy;
create view v_cz (u varchar(40), b int) as select u, b from t_cy;
create view v_cd (d date, b int) as select d, b from t_cy;
alter table t_cy alter column d set default sysdatetime;
create table c_cy as select * from v_cy where 0 = 1;
create table c_cz as select * from v_cz where 0 = 1;
create table c_cd as select * from v_cd where 0 = 1;
select class_name from db_class where class_name in ('c_cy', 'c_cz', 'c_cd') order by 1;
show columns in c_cd;


evaluate 'Case 14: a PL/CSQL procedure with a quoted view name runs ON DUPLICATE KEY UPDATE on the view';
-- no column of v_pk takes a DEFAULT, and the procedure keeps the statement as it was before view translation
create table t_pk (a int primary key, cnt int, b int) dont_reuse_oid;
create table t_pk_src (x int, y int);
insert into t_pk_src values (1, 10), (1, 10), (2, 20);
create view v_pk as select a, cnt, b from t_pk;
insert into t_pk (a, cnt) values (1, 100);
create or replace procedure p_26988_sel () as
begin
    insert into "v_pk" (a) select distinct x from t_pk_src on duplicate key update cnt = t_pk_src.y + cnt;
end;
create or replace procedure p_26988_val () as
begin
    insert into "v_pk" (a) values (1) on duplicate key update cnt = cnt + 5;
end;
call p_26988_sel ();
call p_26988_val ();
select a, cnt, b from t_pk order by a;


evaluate 'Case 15: a view of several queries takes the DEFAULT of its leftmost query';
-- UNION ALL and ALTER VIEW ... ADD QUERY keep one query spec per query, and the column of the leftmost one is a
-- constant in v_ua and v_ud, so the DEFAULT 9 of t_u2 is not taken
create table t_u1 (a int default 5, b int) dont_reuse_oid;
create table t_u2 (a int default 9, b int) dont_reuse_oid;
create view v_ua (a, b) as select 0, b from t_u1 union all select a, b from t_u2;
create view v_ub (a, b) as select a, b from t_u1 union all select a, b from t_u2;
create view v_uc (a, b) as select 0, b from t_u1 union select a, b from t_u2;
create view v_ud (a, b) as select 0, b from t_u1;
alter view v_ud add query select a, b from t_u2;
insert into t_u1 values (1, 1);
insert into t_u2 values (2, 2);
select default (a) from v_ua where b = 1;
select default (a) from v_ub where b = 1;
select default (a) from v_uc where b = 1;
select default (a) from v_ud where b = 1;
create table c_ua as select * from v_ua where 0 = 1;
show columns in c_ua;


evaluate 'Case 16: DEFAULT(col) of a view on a view after the view in the middle changes';
-- the same query run again takes the DEFAULT the view in the middle has now, not the one of the plan cached before
create table t_pc (a int default 1, b int, c int default 3) dont_reuse_oid;
create view v_pc (a int default 100, b int, c int) as select a, b, c from t_pc;
create view v_pc2 as select c, a, b from v_pc;
insert into t_pc values (0, 1, 0);
select default (a), default (c) from v_pc2 where b = 1;
create or replace view v_pc as select c as a, b, a as c from t_pc;
select default (a), default (c) from v_pc2 where b = 1;
alter view v_pc alter column a set default 555;
select default (a), default (c) from v_pc2 where b = 1;


evaluate 'Case 17: a time DEFAULT of a base column that the view leaves out, with a trigger on the base table';
create table t_hid (a int default 15, ts datetime default sysdatetime, b int) dont_reuse_oid;
create table t_hid_log (n int);
create view v_hid as select a, b from t_hid;
create view v_hid2 as select * from v_hid;
create trigger tr_t_hid after insert on t_hid execute insert into t_hid_log values (obj.b);
insert into v_hid (b) values (1);
insert into v_hid default values;
insert into v_hid2 (b) values (2);
select a, ts is not null, b from t_hid order by b;
select n from t_hid_log order by n;


drop procedure p_26988_sel, p_26988_val;
drop trigger tr_t_tr;
drop trigger tr_t_ct;
drop trigger tr_t_hid;
drop view v_re, v_t, v_ex, v_own, v_up, v_mid, v_top, v_tr, v_ou, v_c1, v_c2, v_c1t, v_c2t, v_x1, v_x2, v_n, v_w, v_x, v_na, v_nb, v_nc, v_nd, v_ne, v_nf, v_wa, v_wb, v_xa, v_xb, v_la, v_lb, v_cs, v_cso, v_cy, v_cz, v_cd, v_pk, v_ua, v_ub, v_uc, v_ud, v_hid, v_hid2, v_pc2, v_pc;
drop table t_re, t_t, t_ex, t_own, t_tr, t_tr_log, t_ou, t_c, t_ct, t_ct_log, t_n, t_w, t_x, t_nn, t_ww, t_xx, t_ll, t_cs, c_cs, c_cso, c_cn, t_cy, c_cd, t_pk, t_pk_src, t_u1, t_u2, c_ua, t_hid, t_hid_log, t_pc;
