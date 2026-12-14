/**
 *  This test case verifies CBRD-28671: _db_sensitivity_label refers to a
 *  labeled column by the OID of its _db_attribute row, in the column attr_of,
 *  and _db_attribute has no index on (class_of, attr_id).
 *
 *  A schema change keeps the _db_attribute row of a column, so a label keeps
 *  its attr_of OID. t_oid_27359 saves the attr_of OIDs before the changes,
 *  and a join on them after the changes shows which labels kept their OID.
 *
 *  Coverage:
 *    Case 1:  _db_attribute has the index on (class_of, attr_name, attr_type)
 *             and none on (class_of, attr_id)
 *    Case 2:  attr_of of a label is the _db_attribute row of the labeled column
 *    Case 3:  RENAME COLUMN, CHANGE COLUMN, MODIFY, OWNER TO, RENAME TABLE,
 *             PARTITION BY, REMOVE PARTITIONING, DROP COLUMN of the column
 *             before it, and ADD COLUMN FIRST keep the attr_of OID of a label
 *    Case 4:  in one transaction, DROP COLUMN after RENAME TABLE or OWNER TO
 *             removes the label of the column, DROP ON ALL COLUMNS IN TABLE
 *             after RENAME TABLE removes the labels of the table, DROP TABLE
 *             after RENAME TABLE removes the label of the table, and ROLLBACK
 *             brings the labels back with their attr_of OID
 *    Case 5:  RENAME COLUMN of a superclass keeps the attr_of OID of a label
 *             on the column of its subclass, and DROP COLUMN of the superclass
 *             removes the label on the column of its subclass
 *    Case 6:  the labels of this test are gone after cleanup
 */
drop table if exists t_target_27359, t_oid_27359, t_ren_27359, t_chg_27359, t_mod_27359, t_own_27359, t_rtb_27359, t_rtb2_27359;
drop table if exists t_pby_27359, t_rmp_27359, t_prev_27359, t_first_27359, t_tx_27359, t_txr_27359, t_txo_27359, t_txd_27359, t_txd2_27359;
drop table if exists t_sub_27359, t_super_27359;

create sensitivity label grade 'g_27359' level 27359;
create user u_own_27359;

evaluate 'Case 1: _db_attribute has the index on (class_of, attr_name, attr_type) and none on (class_of, attr_id)';
select index_name, key_order, key_attr_name from db_index_key where class_name = '_db_attribute' order by 1, 2;

evaluate 'Case 2: attr_of of a label is the _db_attribute row of the labeled column';
create table t_target_27359 (a int, b int, c int);
create sensitivity label on column t_target_27359.b (grade = 'g_27359');
select a.class_of.class_name, a.attr_name, a.def_order from _db_sensitivity_label l, _db_attribute a where l.attr_of = a and a.class_of.class_name = 't_target_27359' and a.class_of.owner.name = 'DBA' order by 2;

evaluate 'Case 3: RENAME COLUMN, CHANGE COLUMN, MODIFY, OWNER TO, RENAME TABLE, PARTITION BY, REMOVE PARTITIONING, DROP COLUMN of the column before it, and ADD COLUMN FIRST keep the attr_of OID of a label';
-- the rows of t_mod_27359, t_pby_27359 and t_rmp_27359 make MODIFY, PARTITION BY and REMOVE PARTITIONING rewrite data
create table t_ren_27359 (a int);
create table t_chg_27359 (a int);
create table t_mod_27359 (a int);
insert into t_mod_27359 values (1);
create table t_own_27359 (a int);
create table t_rtb_27359 (a int);
create table t_pby_27359 (a int);
insert into t_pby_27359 values (1), (2);
create table t_rmp_27359 (a int) partition by hash (a) partitions 2;
insert into t_rmp_27359 values (1), (2);
create table t_prev_27359 (a int, b int);
create table t_first_27359 (a int);
create sensitivity label on column t_ren_27359.a, t_chg_27359.a, t_mod_27359.a, t_own_27359.a, t_rtb_27359.a, t_pby_27359.a, t_rmp_27359.a, t_prev_27359.b, t_first_27359.a (grade = 'g_27359');
create table t_oid_27359 (labeled_column varchar(32), attr_of object);
insert into t_oid_27359 select l.attr_of.class_of.class_name || '.' || l.attr_of.attr_name, l.attr_of from _db_sensitivity_label l where l.attr_of.class_of.class_name in ('t_ren_27359', 't_chg_27359', 't_mod_27359', 't_own_27359', 't_rtb_27359', 't_pby_27359', 't_rmp_27359', 't_prev_27359', 't_first_27359') and l.attr_of.class_of.owner.name = 'DBA';
alter table t_ren_27359 rename column a as c;
alter table t_chg_27359 change a c varchar(10);
alter table t_mod_27359 modify a varchar(10);
alter table t_own_27359 owner to u_own_27359;
rename table t_rtb_27359 as t_rtb2_27359;
alter table t_pby_27359 partition by hash (a) partitions 2;
alter table t_rmp_27359 remove partitioning;
alter table t_prev_27359 drop column a;
alter table t_first_27359 add column z int first;
select k.labeled_column, l.attr_of.class_of.owner.name, l.attr_of.class_of.class_name, l.attr_of.attr_name from t_oid_27359 k, _db_sensitivity_label l where k.attr_of = l.attr_of order by 1;

evaluate 'Case 4: in one transaction, DROP COLUMN after RENAME TABLE or OWNER TO removes the label of the column, DROP ON ALL COLUMNS IN TABLE after RENAME TABLE removes the labels of the table, DROP TABLE after RENAME TABLE removes the label of the table, and ROLLBACK brings the labels back with their attr_of OID';
create table t_tx_27359 (a int, b int);
create table t_txo_27359 (a int, b int);
create table t_txd_27359 (a int);
create sensitivity label on column t_tx_27359.a, t_tx_27359.b, t_txo_27359.a, t_txo_27359.b, t_txd_27359.a (grade = 'g_27359');
delete from t_oid_27359;
insert into t_oid_27359 select l.attr_of.class_of.class_name || '.' || l.attr_of.attr_name, l.attr_of from _db_sensitivity_label l where l.attr_of.class_of.class_name in ('t_tx_27359', 't_txo_27359', 't_txd_27359') and l.attr_of.class_of.owner.name = 'DBA';
autocommit off;
rename table t_tx_27359 as t_txr_27359;
alter table t_txr_27359 drop column b;
alter table t_txo_27359 owner to u_own_27359;
alter table u_own_27359.t_txo_27359 drop column b;
rename table t_txd_27359 as t_txd2_27359;
drop table t_txd2_27359;
-- the join on the saved attr_of OID would still find the label after its column is gone
select count(*) from t_oid_27359 k, _db_sensitivity_label l where k.attr_of = l.attr_of and k.labeled_column = 't_txd_27359.a';
select owner_name, class_name, attr_name from db_sensitivity_label where class_name in ('t_tx_27359', 't_txr_27359', 't_txo_27359') order by 1, 2, 3;
drop sensitivity label on all columns in table t_txr_27359;
select owner_name, class_name, attr_name from db_sensitivity_label where class_name in ('t_tx_27359', 't_txr_27359', 't_txo_27359') order by 1, 2, 3;
rollback;
autocommit on;
select k.labeled_column, l.attr_of.class_of.owner.name, l.attr_of.class_of.class_name, l.attr_of.attr_name from t_oid_27359 k, _db_sensitivity_label l where k.attr_of = l.attr_of order by 1;

evaluate 'Case 5: RENAME COLUMN of a superclass keeps the attr_of OID of a label on the column of its subclass, and DROP COLUMN of the superclass removes the label on the column of its subclass';
create table t_super_27359 (a int, b int);
create table t_sub_27359 under t_super_27359;
create sensitivity label on column t_sub_27359.a, t_sub_27359.b (grade = 'g_27359');
delete from t_oid_27359;
insert into t_oid_27359 select l.attr_of.class_of.class_name || '.' || l.attr_of.attr_name, l.attr_of from _db_sensitivity_label l where l.attr_of.class_of.class_name = 't_sub_27359' and l.attr_of.class_of.owner.name = 'DBA';
alter table t_super_27359 rename column a as c;
alter table t_super_27359 drop column b;
select k.labeled_column, l.attr_of.class_of.class_name, l.attr_of.attr_name from t_oid_27359 k, _db_sensitivity_label l where k.attr_of = l.attr_of order by 1;

evaluate 'Case 6: the labels of this test are gone after cleanup';
drop table t_target_27359, t_oid_27359, t_ren_27359, t_chg_27359, t_mod_27359, u_own_27359.t_own_27359, t_rtb2_27359;
drop table t_pby_27359, t_rmp_27359, t_prev_27359, t_first_27359, t_tx_27359, t_txo_27359, t_txd_27359, t_sub_27359, t_super_27359;
drop sensitivity label grade 'g_27359';
drop user u_own_27359;
select count(*) from db_sensitivity_label where grade = 'g_27359';
select count(*) from db_sensitivity_label_grade where name = 'g_27359';
