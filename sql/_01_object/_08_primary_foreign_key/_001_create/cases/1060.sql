/**
 *  This test case creates a table whose foreign key references the primary
 *  key of the same table, the counterpart of 1059 that has no primary key.
 *
 *  It referenced the non-key column a until CBRD-28532, which made CREATE
 *  TABLE refuse that foreign key the way ALTER TABLE does.
 *
 *  Coverage:
 *    Case 1: CREATE TABLE with a foreign key to the primary key of the same table creates fk_p2_a referencing pk_p2_b
 */

drop table if exists p2;


evaluate 'Case 1: CREATE TABLE with a foreign key to the primary key of the same table creates fk_p2_a referencing pk_p2_b';
create table p2 (b int primary key, a int, FOREIGN KEY (a) REFERENCES p2(b));

select attr_name, is_nullable from db_attribute where class_name = 'p2' order by 1,2;

select index_name, is_unique, is_reverse, class_name, owner_name, key_count, is_primary_key, is_foreign_key, filter_expression, have_function, status, referential_index_class_owner_name, referential_index_class_name, referential_index_name, delete_rule, update_rule, referential_match_option, index_type, comment from db_index where class_name = 'p2' order by 1,2;

select * from p2 order by 1,2;


drop table if exists p2;
