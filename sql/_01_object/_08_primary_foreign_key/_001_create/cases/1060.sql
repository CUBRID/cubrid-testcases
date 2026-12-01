-- create table with self reference foreign key
-- the foreign key references the non-key column a, so CREATE TABLE fails (CBRD-28532)

create table p2 (b int primary key, a int,FOREIGN KEY (a) REFERENCES p2(a));

select attr_name, is_nullable from db_attribute where class_name = 'p2' order by 1,2;

select index_name, is_unique, is_reverse, class_name, owner_name, key_count, is_primary_key, is_foreign_key, filter_expression, have_function, status, referential_index_class_owner_name, referential_index_class_name, referential_index_name, delete_rule, update_rule, referential_match_option, index_type, comment from db_index where class_name = 'p2' order by 1,2;

drop table if exists p2;
