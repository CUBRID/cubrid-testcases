/**
 *  This test case verifies CBRD-26490: self referencing foreign key allowed in _db_index system catalog
 *
 *  Before the fix, _db_index.referential_index stayed NULL for a self-referencing
 *  foreign key created inline on a column or at table level, because
 *  smt_check_foreign_key() ran inside do_create_local(), before the class itself
 *  existed. The fix moved that check to allocate_foreign_key(), which runs after
 *  the class and its primary key both exist, so referential_index now resolves
 *  for every self-referencing FK creation path.
 *
 *  Coverage:
 *    Case 1:  table-level FK on a non-PK self column resolves referential_index to the PK
 *    Case 2:  table-level named CONSTRAINT self-referencing FK to the PK
 *    Case 3:  ALTER TABLE ADD FOREIGN KEY self-referencing FK to the PK
 *    Case 4:  ALTER TABLE ADD CONSTRAINT self-referencing FK to the PK
 *    Case 5:  CREATE TABLE with an inline self-referencing FK on the column definition
 */

drop table if exists p2;
evaluate 'Case 1: table-level FK on a non-PK self column resolves referential_index to the PK';
create table p2 (b int primary key, a int,FOREIGN KEY (a) REFERENCES p2(a));

select attr_name, is_nullable from db_attribute where class_name = 'p2' order by 1,2;

select index_name, is_unique, is_reverse, class_name, owner_name, key_count, is_primary_key, is_foreign_key, filter_expression, have_function, status, referential_index_class_owner_name, referential_index_class_name, referential_index_name, delete_rule, update_rule, referential_match_option, index_type, comment from db_index where class_name = 'p2' order by 1,2;

select * from p2 order by 1,2;

drop p2;

drop table if exists p3;
evaluate 'Case 2: table-level named CONSTRAINT self-referencing FK to the PK';
create table p3 (b int primary key, a int, CONSTRAINT fk_p3_a FOREIGN KEY (a) REFERENCES p3(b));

select attr_name, is_nullable from db_attribute where class_name = 'p3' order by 1,2;

select index_name, is_unique, is_reverse, class_name, owner_name, key_count, is_primary_key, is_foreign_key, filter_expression, have_function, status, referential_index_class_owner_name, referential_index_class_name, referential_index_name, delete_rule, update_rule, referential_match_option, index_type, comment from db_index where class_name = 'p3' order by 1,2;

select * from p3 order by 1,2;

drop p3;

drop table if exists p4;
evaluate 'Case 3: ALTER TABLE ADD FOREIGN KEY self-referencing FK to the PK';
create table p4 (b int primary key, a int);

alter table p4 add FOREIGN KEY (a) REFERENCES p4(b);

select attr_name, is_nullable from db_attribute where class_name = 'p4' order by 1,2;

select index_name, is_unique, is_reverse, class_name, owner_name, key_count, is_primary_key, is_foreign_key, filter_expression, have_function, status, referential_index_class_owner_name, referential_index_class_name, referential_index_name, delete_rule, update_rule, referential_match_option, index_type, comment from db_index where class_name = 'p4' order by 1,2;

select * from p4 order by 1,2;

drop p4;

drop table if exists p5;
evaluate 'Case 4: ALTER TABLE ADD CONSTRAINT self-referencing FK to the PK';
create table p5 (b int primary key, a int);

alter table p5 add CONSTRAINT fk_p5_a FOREIGN KEY (a) REFERENCES p5(b);

select attr_name, is_nullable from db_attribute where class_name = 'p5' order by 1,2;

select index_name, is_unique, is_reverse, class_name, owner_name, key_count, is_primary_key, is_foreign_key, filter_expression, have_function, status, referential_index_class_owner_name, referential_index_class_name, referential_index_name, delete_rule, update_rule, referential_match_option, index_type, comment from db_index where class_name = 'p5' order by 1,2;

select * from p5 order by 1,2;

drop p5;

drop table if exists p6;
evaluate 'Case 5: CREATE TABLE with an inline self-referencing FK on the column definition';
create table p6 (b int primary key, a int FOREIGN KEY REFERENCES p6(b));

select attr_name, is_nullable from db_attribute where class_name = 'p6' order by 1,2;

select index_name, is_unique, is_reverse, class_name, owner_name, key_count, is_primary_key, is_foreign_key, filter_expression, have_function, status, referential_index_class_owner_name, referential_index_class_name, referential_index_name, delete_rule, update_rule, referential_match_option, index_type, comment from db_index where class_name = 'p6' order by 1,2;

select * from p6 order by 1,2;

drop p6;
