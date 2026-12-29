/**
 *  This test case verifies CBRD-28042: ALTER TABLE ADD COLUMN on a class that has
 *  subclasses skips the NOT NULL check and the fill of an expression DEFAULT when
 *  only the leaf classes are empty.
 *
 *  ADD COLUMN asks whether the class has rows before it rejects a NOT NULL column
 *  that has no DEFAULT and before it fills the existing rows with an expression
 *  DEFAULT. For a class with subclasses the check looked only at the subclasses,
 *  so the rows of a superclass or of a middle class were not seen when the leaf
 *  classes were empty. The fix looks at the heap of the class itself first and
 *  then at its subclasses.
 *
 *  SYS_DATETIME and SYS_GUID() values change from run to run, so the cases print
 *  only how many rows have a value and how many distinct values there are.
 *  FROM ALL reads the whole hierarchy and FROM ONLY reads one class.
 *
 *  Coverage:
 *    Case 1:  NOT NULL without DEFAULT fails when the class has rows and an empty subclass
 *    Case 2:  DEFAULT SYS_DATETIME fills the rows of a class that has an empty subclass
 *    Case 3:  NOT NULL DEFAULT SYS_GUID() gives each row of the class its own value
 *    Case 4:  DEFAULT SYS_DATETIME fills the rows of the root and the middle class above an empty leaf
 *    Case 5:  NOT NULL without DEFAULT fails when only the middle class has rows
 *    Case 6:  with two superclasses only the one that has rows rejects NOT NULL
 *    Case 7:  add_column_update_hard_default fills the rows of a class that has an empty subclass
 *    Case 8:  a class without subclasses rejects NOT NULL and fills DEFAULT SYS_DATETIME as before
 *    Case 9:  rows in the subclass too are all filled as before
 *    Case 10: rows only in the leaf class reject NOT NULL as before
 *    Case 11: an empty hierarchy accepts NOT NULL as before
 *    Case 12: a hierarchy whose rows were all deleted accepts NOT NULL as before
 *    Case 13: a partitioned table with rows rejects NOT NULL and fills DEFAULT SYS_DATETIME as before
 *    Case 14: a view with a subview rejects NOT NULL and takes DEFAULT SYS_DATETIME as before
 *    Case 15: rows only in a subclass of another user who did not grant SELECT reject NOT NULL
 *    Case 16: with add_column_update_hard_default one ALTER fills two NOT NULL columns and two DEFAULT expression columns of a class that has an empty subclass
 *    Case 17: rows only in the superclass of the altered class do not count, so NOT NULL is accepted as before (control)
 *    Case 18: rows only in the second of three sibling subclasses reject NOT NULL as before (control)
 *    Case 19: rows only in the last of three sibling subclasses reject NOT NULL and are filled by DEFAULT SYS_DATETIME as before (control)
 *    Case 20: an empty hierarchy accepts two NOT NULL columns in one ALTER as before (control)
 *
 *  After each refused ALTER the case checks both the catalog and the rows.
 *  Case 15 runs the ALTER as the owner of the superclass, who cannot read the
 *  subclasses. The check read their heaps through an authorized fetch, which
 *  failed and crashed the standalone engine.
 *  The fix also checks for rows once for the NOT NULL columns without DEFAULT and
 *  once for the DEFAULT expression columns of an ALTER, not once per new column.
 *  Case 16 adds two columns of each kind in one ALTER, so the second column of each
 *  kind uses the answer found for the first. Case 20 does the same with two NOT NULL
 *  columns when that answer is "no rows". Cases 2, 3 and 7 add one column per ALTER.
 *  Cases 18 and 19 make the subclass loop pass empty siblings before it finds the rows.
 */

drop table if exists t_leaf_b, t_mid_b, t_root_b, t_leaf_c, t_mid_c, t_root_c, t_leaf_j, t_mid_j, t_root_j;
drop table if exists t_sub_a, t_sup_a, t_sub_d, t_sup_d, t_sub_g, t_sup_g, t_sub_m, t_sup_m, t_sup_n, t_sub_h, t_sup_h;
drop table if exists t_sub_r, t_sup_r, t_leaf_e, t_mid_e, t_root_e, t_sub_x, t_sup_x, t_solo, t_part;
drop view if exists v_sub_v, v_sup_v;
drop table if exists t_sub_k, t_sup_k, t_leaf_u, t_mid_u, t_root_u;
drop table if exists t_sib_p, t_sib_q, t_sib_r, t_sup_s, t_sib_p2, t_sib_q2, t_sib_r2, t_sup_s2;
drop table if exists t_leaf_w, t_mid_w, t_root_w;


evaluate 'Case 1: NOT NULL without DEFAULT fails when the class has rows and an empty subclass; an error is expected';
create table t_sup_a (a int);
create table t_sub_a under t_sup_a;
insert into t_sup_a values (1), (2);
alter table t_sup_a add column n int not null;
select class_name, attr_name from db_attribute where class_name in ('t_sup_a', 't_sub_a') order by class_name, attr_name;
select * from all t_sup_a order by a;


evaluate 'Case 2: DEFAULT SYS_DATETIME fills the rows of a class that has an empty subclass';
create table t_sup_d (a int);
create table t_sub_d under t_sup_d;
insert into t_sup_d values (1), (2);
alter table t_sup_d add column d datetime default sys_datetime;
select a, if (d is null, 'null', 'filled') from t_sup_d order by a;
select count(*), count(d), count(distinct d) from t_sup_d;
insert into t_sub_d (a) values (3);
select count(*), count(d) from all t_sup_d;


evaluate 'Case 3: NOT NULL DEFAULT SYS_GUID() gives each row of the class its own value';
create table t_sup_g (a int);
create table t_sub_g under t_sup_g;
insert into t_sup_g values (1), (2), (3);
alter table t_sup_g add column g varchar(40) not null default sys_guid();
select a, if (g is null, 'null', 'filled'), length (g) from t_sup_g order by a;
select count(*), count(g), count(distinct g) from t_sup_g;


evaluate 'Case 4: DEFAULT SYS_DATETIME fills the rows of the root and the middle class above an empty leaf';
create table t_root_b (a int);
create table t_mid_b under t_root_b;
create table t_leaf_b under t_mid_b;
insert into t_root_b values (1), (2);
insert into t_mid_b values (3);
alter table t_root_b add column d datetime default sys_datetime;
select count(*), count(d) from only t_root_b;
select count(*), count(d) from only t_mid_b;
select count(*), count(d), count(distinct d) from all t_root_b;


evaluate 'Case 5: NOT NULL without DEFAULT fails when only the middle class has rows; two errors are expected';
create table t_root_c (a int);
create table t_mid_c under t_root_c;
create table t_leaf_c under t_mid_c;
insert into t_mid_c values (1), (2);
alter table t_root_c add column n int not null;
alter table t_mid_c add column m int not null;
select class_name, attr_name from db_attribute where class_name in ('t_root_c', 't_mid_c', 't_leaf_c') order by class_name, attr_name;
select * from all t_root_c order by a;


evaluate 'Case 6: with two superclasses only the one that has rows rejects NOT NULL; one error is expected';
create table t_sup_m (a int);
create table t_sup_n (b int);
create table t_sub_m under t_sup_m, t_sup_n;
insert into t_sup_m values (1);
alter table t_sup_m add column n int not null;
alter table t_sup_n add column k int not null;
select class_name, attr_name from db_attribute where class_name in ('t_sup_m', 't_sup_n', 't_sub_m') order by class_name, attr_name;
select * from all t_sup_m order by a;
select * from all t_sup_n order by b;


evaluate 'Case 7: add_column_update_hard_default fills the rows of a class that has an empty subclass';
create table t_sup_h (a int);
create table t_sub_h under t_sup_h;
insert into t_sup_h values (1), (2);
set system parameters 'add_column_update_hard_default=yes';
alter table t_sup_h add column n int not null;
set system parameters 'add_column_update_hard_default=default';
select a, n from t_sup_h order by a;


evaluate 'Case 8: a class without subclasses rejects NOT NULL and fills DEFAULT SYS_DATETIME as before; one error is expected';
create table t_solo (a int);
insert into t_solo values (1), (2);
alter table t_solo add column n int not null;
alter table t_solo add column d datetime default sys_datetime;
select attr_name from db_attribute where class_name = 't_solo' order by attr_name;
select count(*), count(d), count(distinct d) from t_solo;


evaluate 'Case 9: rows in the subclass too are all filled as before';
create table t_sup_r (a int);
create table t_sub_r under t_sup_r;
insert into t_sup_r values (1), (2);
insert into t_sub_r values (3);
alter table t_sup_r add column g varchar(40) not null default sys_guid();
select count(*), count(g), count(distinct g) from only t_sup_r;
select count(*), count(g), count(distinct g) from all t_sup_r;


evaluate 'Case 10: rows only in the leaf class reject NOT NULL as before; an error is expected';
create table t_root_j (a int);
create table t_mid_j under t_root_j;
create table t_leaf_j under t_mid_j;
insert into t_leaf_j values (1);
alter table t_root_j add column n int not null;
select count(*) from db_attribute where class_name in ('t_root_j', 't_mid_j', 't_leaf_j') and attr_name = 'n';
select * from all t_root_j order by a;


evaluate 'Case 11: an empty hierarchy accepts NOT NULL as before';
create table t_root_e (a int);
create table t_mid_e under t_root_e;
create table t_leaf_e under t_mid_e;
alter table t_root_e add column n int not null;
alter table t_root_e add column d datetime default sys_datetime;
insert into t_root_e (a, n) values (1, 10);
insert into t_leaf_e (a, n) values (2, 20);
select a, n, if (d is null, 'null', 'filled') from all t_root_e order by a;


evaluate 'Case 12: a hierarchy whose rows were all deleted accepts NOT NULL as before';
create table t_sup_x (a int);
create table t_sub_x under t_sup_x;
insert into t_sup_x values (1), (2);
delete from t_sup_x;
alter table t_sup_x add column n int not null;
select class_name, attr_name, is_nullable from db_attribute where class_name in ('t_sup_x', 't_sub_x') and attr_name = 'n' order by class_name;


evaluate 'Case 13: a partitioned table with rows rejects NOT NULL and fills DEFAULT SYS_DATETIME as before; one error is expected';
create table t_part (a int) partition by range (a) (partition p_low values less than (10), partition p_high values less than maxvalue);
insert into t_part values (1), (20);
alter table t_part add column n int not null;
alter table t_part add column d datetime not null default sys_datetime;
select attr_name from db_attribute where class_name = 't_part' order by attr_name;
select count(*), count(d), count(distinct d) from t_part;


evaluate 'Case 14: a view with a subview rejects NOT NULL and takes DEFAULT SYS_DATETIME as before; one error is expected';
create vclass v_sup_v (a int);
create vclass v_sub_v under v_sup_v;
alter vclass v_sup_v add attribute n int not null;
alter vclass v_sup_v add attribute d datetime default sys_datetime;
select class_name, attr_name from db_attribute where class_name in ('v_sup_v', 'v_sub_v') order by class_name, attr_name;


evaluate 'Case 15: rows only in a subclass of another user who did not grant SELECT reject NOT NULL; an error is expected';
create user u_sup_28042;
create user u_sub_28042;
--+ holdcas on;
call login('u_sup_28042', '') on class db_user;
create table t_sup_o (a int);
grant select on t_sup_o to u_sub_28042;
call login('u_sub_28042', '') on class db_user;
create table t_sub_o under u_sup_28042.t_sup_o;
create table t_leaf_o under t_sub_o;
insert into t_sub_o values (1);
call login('u_sup_28042', '') on class db_user;
alter table t_sup_o add column n int not null;
call login('dba', '') on class db_user;
--+ holdcas off;
select owner_name, class_name, attr_name from db_attribute where owner_name in ('U_SUP_28042', 'U_SUB_28042') order by owner_name, class_name, attr_name;
select * from all u_sup_28042.t_sup_o order by a;


evaluate 'Case 16: with add_column_update_hard_default one ALTER fills two NOT NULL columns and two DEFAULT expression columns of a class that has an empty subclass';
create table t_sup_k (a int);
create table t_sub_k under t_sup_k;
insert into t_sup_k values (1), (2);
set system parameters 'add_column_update_hard_default=yes';
alter table t_sup_k add column (n int not null, s varchar(10) not null, d datetime default sys_datetime, g varchar(40) default sys_guid());
set system parameters 'add_column_update_hard_default=default';
select a, n, length (s), if (d is null, 'null', 'filled'), if (g is null, 'null', 'filled') from t_sup_k order by a;
select count(*), count(d), count(g), count(distinct g) from all t_sup_k;


evaluate 'Case 17: rows only in the superclass of the altered class do not count, so NOT NULL is accepted as before';
create table t_root_u (a int);
create table t_mid_u under t_root_u;
create table t_leaf_u under t_mid_u;
insert into t_root_u values (1);
alter table t_mid_u add column n int not null;
select class_name, attr_name from db_attribute where class_name in ('t_root_u', 't_mid_u', 't_leaf_u') order by class_name, attr_name;
select * from all t_root_u order by a;


evaluate 'Case 18: rows only in the second of three sibling subclasses reject NOT NULL as before; an error is expected';
create table t_sup_s (a int);
create table t_sib_p under t_sup_s;
create table t_sib_q under t_sup_s;
create table t_sib_r under t_sup_s;
insert into t_sib_q values (1);
alter table t_sup_s add column n int not null;
select count(*) from db_attribute where class_name in ('t_sup_s', 't_sib_p', 't_sib_q', 't_sib_r') and attr_name = 'n';
select * from all t_sup_s order by a;


evaluate 'Case 19: rows only in the last of three sibling subclasses reject NOT NULL and are filled by DEFAULT SYS_DATETIME as before; one error is expected';
create table t_sup_s2 (a int);
create table t_sib_p2 under t_sup_s2;
create table t_sib_q2 under t_sup_s2;
create table t_sib_r2 under t_sup_s2;
insert into t_sib_r2 values (1);
alter table t_sup_s2 add column n int not null;
alter table t_sup_s2 add column d datetime default sys_datetime;
select count(*) from db_attribute where class_name in ('t_sup_s2', 't_sib_p2', 't_sib_q2', 't_sib_r2') and attr_name = 'n';
select count(*), count(d) from all t_sup_s2;


evaluate 'Case 20: an empty hierarchy accepts two NOT NULL columns in one ALTER as before';
create table t_root_w (a int);
create table t_mid_w under t_root_w;
create table t_leaf_w under t_mid_w;
alter table t_root_w add column (n int not null, m int not null);
insert into t_root_w (a, n, m) values (1, 10, 11);
insert into t_leaf_w (a, n, m) values (2, 20, 21);
select class_name, attr_name, is_nullable from db_attribute where class_name in ('t_root_w', 't_mid_w', 't_leaf_w') and attr_name in ('n', 'm') order by class_name, attr_name;
select a, n, m from all t_root_w order by a;


drop table t_leaf_b, t_mid_b, t_root_b, t_leaf_c, t_mid_c, t_root_c, t_leaf_j, t_mid_j, t_root_j;
drop table t_sub_a, t_sup_a, t_sub_d, t_sup_d, t_sub_g, t_sup_g, t_sub_m, t_sup_m, t_sup_n, t_sub_h, t_sup_h;
drop table t_sub_r, t_sup_r, t_leaf_e, t_mid_e, t_root_e, t_sub_x, t_sup_x, t_solo, t_part;
drop view v_sub_v, v_sup_v;
drop table u_sub_28042.t_leaf_o, u_sub_28042.t_sub_o, u_sup_28042.t_sup_o;
drop user u_sub_28042;
drop user u_sup_28042;
drop table t_sub_k, t_sup_k, t_leaf_u, t_mid_u, t_root_u;
drop table t_sib_p, t_sib_q, t_sib_r, t_sup_s, t_sib_p2, t_sib_q2, t_sib_r2, t_sup_s2;
drop table t_leaf_w, t_mid_w, t_root_w;
