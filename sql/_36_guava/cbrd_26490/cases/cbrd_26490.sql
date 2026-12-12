/**
 *  This test case verifies CBRD-26490: self referencing foreign key allowed in _db_index system catalog
 *
 *  Before the fix, db_index.referential_index_name stayed NULL for a
 *  self-referencing foreign key, because the lookup of the referenced
 *  primary key row of _db_index ran inside smt_check_foreign_key(), during
 *  the template processing of CREATE TABLE, before the class itself existed. The
 *  fix (CUBRID/cubrid#6825) moved that lookup into allocate_foreign_key(),
 *  which runs after the class and its primary key both exist, so
 *  referential_index_name now resolves for a self-referencing FK created by
 *  CREATE TABLE as well (Case 1, Case 2, Case 5).
 *  Case 3 and Case 4 (ALTER TABLE) already resolved before the fix - they
 *  guard the ALTER TABLE path, whose lookup the fix also moved.
 *
 *  Coverage:
 *    Case 1:  table-level unnamed FK to the PK resolves referential_index_name to the PK
 *    Case 2:  table-level named CONSTRAINT self-referencing FK to the PK
 *    Case 3:  ALTER TABLE ADD FOREIGN KEY self-referencing FK to the PK
 *    Case 4:  ALTER TABLE ADD CONSTRAINT self-referencing FK to the PK
 *    Case 5:  CREATE TABLE with an inline self-referencing FK on the column definition
 *    Case 6:  CREATE TABLE with a self-referencing FK that omits the referenced column list resolves to the PK
 *    Case 7:  CREATE TABLE AS SELECT with a self-referencing FK resolves referential_index_name to the PK
 *    Case 8:  a self-referencing FK created by a non-DBA owner resolves the owner and the PK
 */

evaluate 'Case 1: table-level unnamed FK to the PK resolves referential_index_name to the PK';
drop table if exists p2;
create table p2 (b int primary key, a int,FOREIGN KEY (a) REFERENCES p2(b));

select attr_name, is_nullable from db_attribute where class_name = 'p2' order by 1,2;

select index_name, is_unique, is_reverse, class_name, owner_name, key_count, is_primary_key, is_foreign_key, filter_expression, have_function, status, referential_index_class_owner_name, referential_index_class_name, referential_index_name, delete_rule, update_rule, referential_match_option, index_type, comment from db_index where class_name = 'p2' order by 1,2;

select * from p2 order by 1,2;

drop p2;

evaluate 'Case 2: table-level named CONSTRAINT self-referencing FK to the PK';
drop table if exists p3;
create table p3 (b int primary key, a int, CONSTRAINT fk_p3_a FOREIGN KEY (a) REFERENCES p3(b));

select attr_name, is_nullable from db_attribute where class_name = 'p3' order by 1,2;

select index_name, is_unique, is_reverse, class_name, owner_name, key_count, is_primary_key, is_foreign_key, filter_expression, have_function, status, referential_index_class_owner_name, referential_index_class_name, referential_index_name, delete_rule, update_rule, referential_match_option, index_type, comment from db_index where class_name = 'p3' order by 1,2;

select * from p3 order by 1,2;

drop p3;

evaluate 'Case 3: ALTER TABLE ADD FOREIGN KEY self-referencing FK to the PK';
drop table if exists p4;
create table p4 (b int primary key, a int);

alter table p4 add FOREIGN KEY (a) REFERENCES p4(b);

select attr_name, is_nullable from db_attribute where class_name = 'p4' order by 1,2;

select index_name, is_unique, is_reverse, class_name, owner_name, key_count, is_primary_key, is_foreign_key, filter_expression, have_function, status, referential_index_class_owner_name, referential_index_class_name, referential_index_name, delete_rule, update_rule, referential_match_option, index_type, comment from db_index where class_name = 'p4' order by 1,2;

select * from p4 order by 1,2;

drop p4;

evaluate 'Case 4: ALTER TABLE ADD CONSTRAINT self-referencing FK to the PK';
drop table if exists p5;
create table p5 (b int primary key, a int);

alter table p5 add CONSTRAINT fk_p5_a FOREIGN KEY (a) REFERENCES p5(b);

select attr_name, is_nullable from db_attribute where class_name = 'p5' order by 1,2;

select index_name, is_unique, is_reverse, class_name, owner_name, key_count, is_primary_key, is_foreign_key, filter_expression, have_function, status, referential_index_class_owner_name, referential_index_class_name, referential_index_name, delete_rule, update_rule, referential_match_option, index_type, comment from db_index where class_name = 'p5' order by 1,2;

select * from p5 order by 1,2;

drop p5;

evaluate 'Case 5: CREATE TABLE with an inline self-referencing FK on the column definition';
drop table if exists p6;
create table p6 (b int primary key, a int FOREIGN KEY REFERENCES p6(b));

select attr_name, is_nullable from db_attribute where class_name = 'p6' order by 1,2;

select index_name, is_unique, is_reverse, class_name, owner_name, key_count, is_primary_key, is_foreign_key, filter_expression, have_function, status, referential_index_class_owner_name, referential_index_class_name, referential_index_name, delete_rule, update_rule, referential_match_option, index_type, comment from db_index where class_name = 'p6' order by 1,2;

select * from p6 order by 1,2;

drop p6;

evaluate 'Case 6: CREATE TABLE with a self-referencing FK that omits the referenced column list resolves to the PK';
drop table if exists p7, p8;
create table p7 (b int primary key, a int foreign key references p7);
create table p8 (b int primary key, a int, foreign key (a) references p8);

select class_name, index_name, referential_index_class_owner_name, referential_index_class_name, referential_index_name from db_index where class_name in ('p7', 'p8') order by 1, 2;

drop table p7, p8;

evaluate 'Case 7: CREATE TABLE AS SELECT with a self-referencing FK resolves referential_index_name to the PK';
drop table if exists p9;
create table p9 (b int primary key, a int, foreign key (a) references p9(b)) as select 1 as b, 1 as a from db_root;

select class_name, index_name, referential_index_class_owner_name, referential_index_class_name, referential_index_name from db_index where class_name = 'p9' order by 1, 2;

select b, a from p9 order by 1;

drop table p9;

evaluate 'Case 8: a self-referencing FK created by a non-DBA owner resolves the owner and the PK';
create user u_cbrd26490;
--+ holdcas on;
call login('u_cbrd26490', '') on class db_user;
drop table if exists p10;
create table p10 (b int primary key, a int, foreign key (a) references p10(b));
call login('dba', '') on class db_user;
--+ holdcas off;

select class_name, owner_name, index_name, referential_index_class_owner_name, referential_index_class_name, referential_index_name from db_index where class_name = 'p10' order by 1, 2, 3;

drop table u_cbrd26490.p10;
drop user u_cbrd26490;
