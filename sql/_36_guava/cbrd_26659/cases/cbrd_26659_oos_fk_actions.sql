/**
 *  This test case verifies CBRD-26659: foreign key checks and referential actions on rows whose key or payload is stored out of row
 *
 *  A record larger than the inline target of 4060 bytes on a 16 KB page moves its large
 *  variable-length values out of row (OOS). In Cases 1 to 6 the value out of row is the
 *  5107-byte BIT VARYING key of the foreign key, alone or after an INT column, and two
 *  parent keys differ only in the last byte. In Cases 7 to 12 the key is INT and the value
 *  out of row is a 5107-byte BIT VARYING payload. Each of these four scenarios rejects child
 *  keys with no parent and a duplicate parent key, then runs one referential action.
 *  Cases 15 to 24 run the actions that Cases 1 to 12 leave out, over three more scenarios in which
 *  a parent has one child table for each action: NO ACTION and RESTRICT on a 5107-byte key, ON DELETE
 *  SET NULL, ON DELETE RESTRICT with the default ON UPDATE action, and ON DELETE CASCADE on a key of
 *  INT and 5107-byte columns, and ON UPDATE SET NULL, ON UPDATE RESTRICT with the default ON DELETE
 *  action, and ON DELETE CASCADE on an INT key with 5107-byte payloads. In the last two a grandchild
 *  with ON DELETE RESTRICT blocks the cascade until its row is deleted.
 *  Each case prints the rows of the tables with the length and the MD5 of each large value,
 *  and the cases that set up a scenario also print the HAS_OOS flag of the record header,
 *  which the SELECT_RECORD_INFO hint returns as the value 8 in t_flags.
 *
 *  Coverage:
 *    Case 1:  parent and child rows with a 5107-byte BIT VARYING key go out of row and read back whole
 *    Case 2:  child keys with no parent and a duplicate parent key are rejected with an error and change no row
 *    Case 3:  ON DELETE CASCADE deletes the two children of the deleted parent and keeps the child with a NULL key
 *    Case 4:  with a key of INT and 5107-byte BIT VARYING columns, parent and child rows go out of row and read back whole
 *    Case 5:  child keys with no parent and a duplicate parent key are rejected with an error and change no row
 *    Case 6:  ON UPDATE SET NULL sets both key columns of the two children of the updated parent to NULL
 *    Case 7:  with an INT key and a 5107-byte BIT VARYING payload, parent and child rows go out of row and read back whole
 *    Case 8:  child keys with no parent and a duplicate parent key are rejected with an error and change no row
 *    Case 9:  ON DELETE SET NULL sets the key of the two children of the deleted parent to NULL and keeps their payloads
 *    Case 10: with a key of two INT columns and a 5107-byte payload, parent and child rows go out of row and read back whole
 *    Case 11: child keys with no parent and a duplicate parent key are rejected with an error and change no row
 *    Case 12: NO ACTION rejects the DELETE and the key UPDATE of a referenced parent with an error and changes no row
 *    Case 13: ALTER TABLE ADD FOREIGN KEY is rejected with an error while a child key out of row has no parent
 *    Case 14: after the child key takes the parent key, ALTER TABLE ADD FOREIGN KEY succeeds
 *    Case 15: with a 5107-byte BIT VARYING key, a parent and its NO ACTION and RESTRICT children go out of row and read back whole
 *    Case 16: NO ACTION and RESTRICT reject the DELETE and the key UPDATE of a referenced parent, also with an unreferenced parent in the statement, and a key UPDATE to a duplicate is rejected, all with an error and no row changed
 *    Case 17: the parent with no child takes a new key and is deleted
 *    Case 18: with a key of INT and 5107-byte BIT VARYING columns, a parent, its SET NULL, RESTRICT and CASCADE children and a grandchild go out of row and read back whole
 *    Case 19: a child key with another tenant, the DELETE and the key UPDATE of a parent under RESTRICT, and a cascade into a child that a grandchild holds under RESTRICT are rejected with an error and change no row
 *    Case 20: after the grandchild row is deleted, one DELETE sets the keys of the SET NULL children to NULL and deletes the CASCADE children, and ROLLBACK restores them
 *    Case 21: the same DELETE commits
 *    Case 22: with an INT key and 5107-byte BIT VARYING payloads, a parent, its SET NULL, RESTRICT and CASCADE children and a grandchild go out of row and read back whole
 *    Case 23: the DELETE and the key UPDATE of a parent under RESTRICT, a key UPDATE of two parents of which one is under RESTRICT, and a cascade into a child that a grandchild holds are rejected with an error and change no row
 *    Case 24: ON UPDATE SET NULL sets the key of the two children of the updated parent to NULL and keeps their payloads, and after the grandchild row is deleted ON DELETE CASCADE deletes the two children of the deleted parent
 */

-- clear the tables that an earlier run may have left, each child table before its parent
drop table if exists t_fk_child;
drop table if exists t_fk_parent;

evaluate 'Case 1: parent and child rows with a 5107-byte BIT VARYING key go out of row and read back whole';
-- each key is 1701 + 1703 + 1703 = 5107 bytes of BIT VARYING, written as hex text, above the inline target of 4060 bytes by over 1000 bytes, so the key moves out of row in each row that holds one
-- the key of parent 2 equals the key of parent 1 up to the last byte, c4 instead of c3, and child 13 holds a NULL key
create table t_fk_parent (id int, note int, tenant int, k bit varying, constraint pk_fk_parent primary key (k));
create table t_fk_child (id int, note int, tenant int, k bit varying, constraint fk_child_parent foreign key (k) references t_fk_parent (k) on delete cascade);
insert into t_fk_parent values (1, 101, 7, cast(concat(repeat('a1', 1701), repeat('b2', 1703), repeat('c3', 1703)) as bit varying)), (2, 202, 7, cast(concat(repeat('a1', 1701), repeat('b2', 1703), repeat('c3', 1702), 'c4') as bit varying));
insert into t_fk_child values (11, 111, 7, cast(concat(repeat('a1', 1701), repeat('b2', 1703), repeat('c3', 1703)) as bit varying)), (12, 222, 7, cast(concat(repeat('a1', 1701), repeat('b2', 1703), repeat('c3', 1703)) as bit varying)), (13, 333, null, null);
select id, note, tenant, octet_length(k), md5(k) from t_fk_parent order by id;
select id, note, tenant, octet_length(k), md5(k) from t_fk_child order by id;
-- the SELECT_RECORD_INFO hint reads every slot of the heap, also a row that a DELETE or a rolled-back statement left and vacuum has not yet removed, so this file runs it only on a table that no DELETE and no rejected or rolled-back statement has touched since its CREATE
-- the filter t_insid is not null and t_delid is null keeps only live records: a slot without a record, such as one that vacuum emptied or an undone INSERT left, has no insert MVCCID, and a deleted record that vacuum has not yet removed has a delete MVCCID
select /*+ SELECT_RECORD_INFO */ id, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_fk_parent where t_insid is not null and t_delid is null order by id;
select /*+ SELECT_RECORD_INFO */ id, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_fk_child where t_insid is not null and t_delid is null order by id;

evaluate 'Case 2: child keys with no parent and a duplicate parent key are rejected with an error and change no row';
-- the key d4-e5-f6 matches no parent
insert into t_fk_child values (90, 999, 7, cast(concat(repeat('d4', 1701), repeat('e5', 1703), repeat('f6', 1703)) as bit varying));
select id, note, tenant, octet_length(k), md5(k) from t_fk_parent order by id;
select id, note, tenant, octet_length(k), md5(k) from t_fk_child order by id;
-- the first row refers to parent 2 and the second row to no parent
insert into t_fk_child values (91, 999, 7, cast(concat(repeat('a1', 1701), repeat('b2', 1703), repeat('c3', 1702), 'c4') as bit varying)), (92, 999, 7, cast(concat(repeat('d4', 1701), repeat('e5', 1703), repeat('f6', 1703)) as bit varying));
select id, note, tenant, octet_length(k), md5(k) from t_fk_parent order by id;
select id, note, tenant, octet_length(k), md5(k) from t_fk_child order by id;
update t_fk_child set k = cast(concat(repeat('d4', 1701), repeat('e5', 1703), repeat('f6', 1703)) as bit varying), note = 999 where id = 11;
select id, note, tenant, octet_length(k), md5(k) from t_fk_parent order by id;
select id, note, tenant, octet_length(k), md5(k) from t_fk_child order by id;
-- the key of parent 1 once more
insert into t_fk_parent values (90, 999, 7, cast(concat(repeat('a1', 1701), repeat('b2', 1703), repeat('c3', 1703)) as bit varying));
select id, note, tenant, octet_length(k), md5(k) from t_fk_parent order by id;
select id, note, tenant, octet_length(k), md5(k) from t_fk_child order by id;

evaluate 'Case 3: ON DELETE CASCADE deletes the two children of the deleted parent and keeps the child with a NULL key';
-- children 11 and 12 hold the key of parent 1
delete from t_fk_parent where id = 1;
select id, note, tenant, octet_length(k), md5(k) from t_fk_parent order by id;
select id, note, tenant, octet_length(k), md5(k) from t_fk_child order by id;

evaluate 'Case 4: with a key of INT and 5107-byte BIT VARYING columns, parent and child rows go out of row and read back whole';
drop table if exists t_fk_child;
drop table if exists t_fk_parent;
-- the rows of Case 1 again, with the key (tenant, k) and ON UPDATE SET NULL: the 5107-byte k moves out of row as in Case 1
create table t_fk_parent (id int, note int, tenant int, k bit varying, constraint pk_fk_parent primary key (tenant, k));
create table t_fk_child (id int, note int, tenant int, k bit varying, constraint fk_child_parent foreign key (tenant, k) references t_fk_parent (tenant, k) on update set null);
insert into t_fk_parent values (1, 101, 7, cast(concat(repeat('a1', 1701), repeat('b2', 1703), repeat('c3', 1703)) as bit varying)), (2, 202, 7, cast(concat(repeat('a1', 1701), repeat('b2', 1703), repeat('c3', 1702), 'c4') as bit varying));
insert into t_fk_child values (11, 111, 7, cast(concat(repeat('a1', 1701), repeat('b2', 1703), repeat('c3', 1703)) as bit varying)), (12, 222, 7, cast(concat(repeat('a1', 1701), repeat('b2', 1703), repeat('c3', 1703)) as bit varying)), (13, 333, null, null);
select id, note, tenant, octet_length(k), md5(k) from t_fk_parent order by id;
select id, note, tenant, octet_length(k), md5(k) from t_fk_child order by id;
select /*+ SELECT_RECORD_INFO */ id, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_fk_parent where t_insid is not null and t_delid is null order by id;
select /*+ SELECT_RECORD_INFO */ id, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_fk_child where t_insid is not null and t_delid is null order by id;

evaluate 'Case 5: child keys with no parent and a duplicate parent key are rejected with an error and change no row';
-- the key d4-e5-f6 matches no parent
insert into t_fk_child values (90, 999, 7, cast(concat(repeat('d4', 1701), repeat('e5', 1703), repeat('f6', 1703)) as bit varying));
select id, note, tenant, octet_length(k), md5(k) from t_fk_parent order by id;
select id, note, tenant, octet_length(k), md5(k) from t_fk_child order by id;
-- the first row refers to parent 2 and the second row to no parent
insert into t_fk_child values (91, 999, 7, cast(concat(repeat('a1', 1701), repeat('b2', 1703), repeat('c3', 1702), 'c4') as bit varying)), (92, 999, 7, cast(concat(repeat('d4', 1701), repeat('e5', 1703), repeat('f6', 1703)) as bit varying));
select id, note, tenant, octet_length(k), md5(k) from t_fk_parent order by id;
select id, note, tenant, octet_length(k), md5(k) from t_fk_child order by id;
update t_fk_child set k = cast(concat(repeat('d4', 1701), repeat('e5', 1703), repeat('f6', 1703)) as bit varying), note = 999 where id = 11;
select id, note, tenant, octet_length(k), md5(k) from t_fk_parent order by id;
select id, note, tenant, octet_length(k), md5(k) from t_fk_child order by id;
-- the key of parent 1 once more
insert into t_fk_parent values (90, 999, 7, cast(concat(repeat('a1', 1701), repeat('b2', 1703), repeat('c3', 1703)) as bit varying));
select id, note, tenant, octet_length(k), md5(k) from t_fk_parent order by id;
select id, note, tenant, octet_length(k), md5(k) from t_fk_child order by id;

evaluate 'Case 6: ON UPDATE SET NULL sets both key columns of the two children of the updated parent to NULL';
-- children 11 and 12 hold the key of parent 1
update t_fk_parent set k = cast(concat(repeat('d4', 1701), repeat('e5', 1703), repeat('f6', 1703)) as bit varying) where id = 1;
select id, note, tenant, octet_length(k), md5(k) from t_fk_parent order by id;
select id, note, tenant, octet_length(k), md5(k) from t_fk_child order by id;

evaluate 'Case 7: with an INT key and a 5107-byte BIT VARYING payload, parent and child rows go out of row and read back whole';
drop table if exists t_fk_child;
drop table if exists t_fk_parent;
-- each payload v except that of child 13 is 5107 bytes of BIT VARYING, written as hex text, above the inline target of 4060 bytes by over 1000 bytes, so v moves out of row
-- child 13 has a NULL key and a 1-byte payload, far below the target
create table t_fk_parent (id int, note int, tenant int, k int, v bit varying, constraint pk_fk_parent primary key (k));
create table t_fk_child (id int, note int, tenant int, k int, v bit varying, constraint fk_child_parent foreign key (k) references t_fk_parent (k) on delete set null);
insert into t_fk_parent values (1, 101, 7, 101, cast(repeat('a1', 5107) as bit varying)), (2, 202, 7, 202, cast(repeat('b2', 5107) as bit varying));
insert into t_fk_child values (11, 111, 7, 101, cast(repeat('a1', 5107) as bit varying)), (12, 222, 7, 101, cast(repeat('b2', 5107) as bit varying)), (13, 333, null, null, X'01');
select id, note, tenant, k, octet_length(v), md5(v) from t_fk_parent order by id;
select id, note, tenant, k, octet_length(v), md5(v) from t_fk_child order by id;
select /*+ SELECT_RECORD_INFO */ id, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_fk_parent where t_insid is not null and t_delid is null order by id;
select /*+ SELECT_RECORD_INFO */ id, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_fk_child where t_insid is not null and t_delid is null order by id;

evaluate 'Case 8: child keys with no parent and a duplicate parent key are rejected with an error and change no row';
-- the key 303 matches no parent
insert into t_fk_child values (90, 999, 7, 303, cast(repeat('a1', 5107) as bit varying));
select id, note, tenant, k, octet_length(v), md5(v) from t_fk_parent order by id;
select id, note, tenant, k, octet_length(v), md5(v) from t_fk_child order by id;
-- the first row refers to parent 2 and the second row to no parent
insert into t_fk_child values (91, 999, 7, 202, cast(repeat('a1', 5107) as bit varying)), (92, 999, 7, 303, cast(repeat('b2', 5107) as bit varying));
select id, note, tenant, k, octet_length(v), md5(v) from t_fk_parent order by id;
select id, note, tenant, k, octet_length(v), md5(v) from t_fk_child order by id;
update t_fk_child set k = 303, note = 999 where id = 11;
select id, note, tenant, k, octet_length(v), md5(v) from t_fk_parent order by id;
select id, note, tenant, k, octet_length(v), md5(v) from t_fk_child order by id;
-- the key of parent 1 once more
insert into t_fk_parent values (90, 999, 7, 101, cast(repeat('a1', 5107) as bit varying));
select id, note, tenant, k, octet_length(v), md5(v) from t_fk_parent order by id;
select id, note, tenant, k, octet_length(v), md5(v) from t_fk_child order by id;

evaluate 'Case 9: ON DELETE SET NULL sets the key of the two children of the deleted parent to NULL and keeps their payloads';
-- children 11 and 12 hold the key 101 of parent 1
delete from t_fk_parent where id = 1;
select id, note, tenant, k, octet_length(v), md5(v) from t_fk_parent order by id;
select id, note, tenant, k, octet_length(v), md5(v) from t_fk_child order by id;

evaluate 'Case 10: with a key of two INT columns and a 5107-byte payload, parent and child rows go out of row and read back whole';
drop table if exists t_fk_child;
drop table if exists t_fk_parent;
-- the rows of Case 7 again, with the key (tenant, k) and NO ACTION: the 5107-byte v moves out of row as in Case 7
create table t_fk_parent (id int, note int, tenant int, k int, v bit varying, constraint pk_fk_parent primary key (tenant, k));
create table t_fk_child (id int, note int, tenant int, k int, v bit varying, constraint fk_child_parent foreign key (tenant, k) references t_fk_parent (tenant, k) on delete no action on update no action);
insert into t_fk_parent values (1, 101, 7, 101, cast(repeat('a1', 5107) as bit varying)), (2, 202, 7, 202, cast(repeat('b2', 5107) as bit varying));
insert into t_fk_child values (11, 111, 7, 101, cast(repeat('a1', 5107) as bit varying)), (12, 222, 7, 101, cast(repeat('b2', 5107) as bit varying)), (13, 333, null, null, X'01');
select id, note, tenant, k, octet_length(v), md5(v) from t_fk_parent order by id;
select id, note, tenant, k, octet_length(v), md5(v) from t_fk_child order by id;
select /*+ SELECT_RECORD_INFO */ id, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_fk_parent where t_insid is not null and t_delid is null order by id;
select /*+ SELECT_RECORD_INFO */ id, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_fk_child where t_insid is not null and t_delid is null order by id;

evaluate 'Case 11: child keys with no parent and a duplicate parent key are rejected with an error and change no row';
-- the key 303 matches no parent
insert into t_fk_child values (90, 999, 7, 303, cast(repeat('a1', 5107) as bit varying));
select id, note, tenant, k, octet_length(v), md5(v) from t_fk_parent order by id;
select id, note, tenant, k, octet_length(v), md5(v) from t_fk_child order by id;
-- the first row refers to parent 2 and the second row to no parent
insert into t_fk_child values (91, 999, 7, 202, cast(repeat('a1', 5107) as bit varying)), (92, 999, 7, 303, cast(repeat('b2', 5107) as bit varying));
select id, note, tenant, k, octet_length(v), md5(v) from t_fk_parent order by id;
select id, note, tenant, k, octet_length(v), md5(v) from t_fk_child order by id;
update t_fk_child set k = 303, note = 999 where id = 11;
select id, note, tenant, k, octet_length(v), md5(v) from t_fk_parent order by id;
select id, note, tenant, k, octet_length(v), md5(v) from t_fk_child order by id;
-- the key of parent 1 once more
insert into t_fk_parent values (90, 999, 7, 101, cast(repeat('a1', 5107) as bit varying));
select id, note, tenant, k, octet_length(v), md5(v) from t_fk_parent order by id;
select id, note, tenant, k, octet_length(v), md5(v) from t_fk_child order by id;

evaluate 'Case 12: NO ACTION rejects the DELETE and the key UPDATE of a referenced parent with an error and changes no row';
-- children 11 and 12 hold the key (7, 101) of parent 1
delete from t_fk_parent where id = 1;
select id, note, tenant, k, octet_length(v), md5(v) from t_fk_parent order by id;
select id, note, tenant, k, octet_length(v), md5(v) from t_fk_child order by id;
update t_fk_parent set k = 303 where id = 1;
select id, note, tenant, k, octet_length(v), md5(v) from t_fk_parent order by id;
select id, note, tenant, k, octet_length(v), md5(v) from t_fk_child order by id;

evaluate 'Case 13: ALTER TABLE ADD FOREIGN KEY is rejected with an error while a child key out of row has no parent';
drop table if exists t_fk_child;
drop table if exists t_fk_parent;
-- the keys of Case 1: child 11 holds the key of parent 1, and child 12 the key that differs from it only in the last byte, which has no parent here
create table t_fk_parent (id int, k bit varying primary key);
create table t_fk_child (id int, k bit varying);
insert into t_fk_parent values (1, cast(concat(repeat('a1', 1701), repeat('b2', 1703), repeat('c3', 1703)) as bit varying));
insert into t_fk_child values (11, cast(concat(repeat('a1', 1701), repeat('b2', 1703), repeat('c3', 1703)) as bit varying)), (12, cast(concat(repeat('a1', 1701), repeat('b2', 1703), repeat('c3', 1702), 'c4') as bit varying));
alter table t_fk_child add constraint fk_child_parent foreign key (k) references t_fk_parent (k);
select id, octet_length(k), md5(k) from t_fk_child order by id;
select /*+ SELECT_RECORD_INFO */ id, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_fk_child where t_insid is not null and t_delid is null order by id;
select count(*) from db_index where class_name = 't_fk_child' and is_foreign_key = 'YES';

evaluate 'Case 14: after the child key takes the parent key, ALTER TABLE ADD FOREIGN KEY succeeds';
update t_fk_child set k = cast(concat(repeat('a1', 1701), repeat('b2', 1703), repeat('c3', 1703)) as bit varying) where id = 12;
alter table t_fk_child add constraint fk_child_parent foreign key (k) references t_fk_parent (k);
select index_name, is_foreign_key from db_index where class_name = 't_fk_child' order by index_name;
select id, octet_length(k), md5(k) from t_fk_child order by id;
select id, octet_length(k), md5(k) from t_fk_parent order by id;

evaluate 'Case 15: with a 5107-byte BIT VARYING key, a parent and its NO ACTION and RESTRICT children go out of row and read back whole';
drop table if exists t_fk_keys;
-- Cases 15 to 24 take their keys from t_fk_keys: each is 1701 + 1703 + 1703 = 5107 bytes of BIT VARYING, written as hex text, above the inline target of 4060 bytes by over 1000 bytes
-- ka and kb are the keys of Case 1 and differ only in the last byte, and so do kc and kd
create table t_fk_keys (name varchar(2) primary key, k bit varying);
insert into t_fk_keys values ('ka', cast(concat(repeat('a1', 1701), repeat('b2', 1703), repeat('c3', 1703)) as bit varying)), ('kb', cast(concat(repeat('a1', 1701), repeat('b2', 1703), repeat('c3', 1702), 'c4') as bit varying)), ('kc', cast(concat(repeat('d4', 1701), repeat('e5', 1703), repeat('f6', 1703)) as bit varying)), ('kd', cast(concat(repeat('d4', 1701), repeat('e5', 1703), repeat('f6', 1702), 'f7') as bit varying));
drop view if exists v_fk_ks_children;
drop table if exists t_fk_ks_restrict, t_fk_ks_noaction, t_fk_ks_parent;
create table t_fk_ks_parent (id int, note int, k bit varying, constraint pk_fk_ks_parent primary key (k));
create table t_fk_ks_noaction (id int, note int, k bit varying, constraint fk_ks_noaction foreign key (k) references t_fk_ks_parent (k) on delete no action on update no action);
create table t_fk_ks_restrict (id int, note int, k bit varying, constraint fk_ks_restrict foreign key (k) references t_fk_ks_parent (k) on delete restrict on update restrict);
create view v_fk_ks_children as select 'noaction' as fk, id, note, octet_length(k) as k_octets, md5(k) as k_md5 from t_fk_ks_noaction union all select 'restrict', id, note, octet_length(k), md5(k) from t_fk_ks_restrict;
-- children 11 and 12 hold the key of parent 1, child 21 the key of parent 2, and parent 3 has no child
insert into t_fk_ks_parent values (1, 101, (select k from t_fk_keys where name = 'ka')), (2, 202, (select k from t_fk_keys where name = 'kb')), (3, 303, (select k from t_fk_keys where name = 'kc'));
insert into t_fk_ks_noaction values (11, 111, (select k from t_fk_keys where name = 'ka')), (12, 112, (select k from t_fk_keys where name = 'ka'));
insert into t_fk_ks_restrict values (21, 121, (select k from t_fk_keys where name = 'kb')), (22, 122, null);
select id, note, octet_length(k), md5(k) from t_fk_ks_parent order by id;
select fk, id, note, k_octets, k_md5 from v_fk_ks_children order by fk, id;
-- as in Case 1, the record-info scans of Cases 15, 18 and 22 run on new tables that no DELETE and no rejected statement has touched
select /*+ SELECT_RECORD_INFO */ 'noaction' as tbl, id, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_fk_ks_noaction where t_insid is not null and t_delid is null union all select /*+ SELECT_RECORD_INFO */ 'parent', id, case when mod(t_flags, 16) >= 8 then 1 else 0 end from t_fk_ks_parent where t_insid is not null and t_delid is null union all select /*+ SELECT_RECORD_INFO */ 'restrict', id, case when mod(t_flags, 16) >= 8 then 1 else 0 end from t_fk_ks_restrict where t_insid is not null and t_delid is null order by 1, 2;

evaluate 'Case 16: NO ACTION and RESTRICT reject the DELETE and the key UPDATE of a referenced parent, also with an unreferenced parent in the statement, and a key UPDATE to a duplicate is rejected, all with an error and no row changed';
-- parent 1 is referenced under NO ACTION and parent 2 under RESTRICT
delete from t_fk_ks_parent where id = 1;
update t_fk_ks_parent set k = (select k from t_fk_keys where name = 'kd') where id = 1;
delete from t_fk_ks_parent where id = 2;
update t_fk_ks_parent set k = (select k from t_fk_keys where name = 'kd') where id = 2;
-- parent 3 has no child, and the statement also deletes parent 2
delete from t_fk_ks_parent where id in (2, 3);
-- ka is the key of parent 1
update t_fk_ks_parent set k = (select k from t_fk_keys where name = 'ka') where id = 3;
select id, note, octet_length(k), md5(k) from t_fk_ks_parent order by id;
select fk, id, note, k_octets, k_md5 from v_fk_ks_children order by fk, id;

evaluate 'Case 17: the parent with no child takes a new key and is deleted';
update t_fk_ks_parent set k = (select k from t_fk_keys where name = 'kd') where id = 3;
select id, note, octet_length(k), md5(k) from t_fk_ks_parent order by id;
delete from t_fk_ks_parent where id = 3;
select id, note, octet_length(k), md5(k) from t_fk_ks_parent order by id;
select fk, id, note, k_octets, k_md5 from v_fk_ks_children order by fk, id;

evaluate 'Case 18: with a key of INT and 5107-byte BIT VARYING columns, a parent, its SET NULL, RESTRICT and CASCADE children and a grandchild go out of row and read back whole';
drop view if exists v_fk_kc_children;
drop table if exists t_fk_kc_guard, t_fk_kc_cascade, t_fk_kc_restrict, t_fk_kc_setnull, t_fk_kc_parent;
create table t_fk_kc_parent (id int, note int, tenant int, k bit varying, constraint pk_fk_kc_parent primary key (tenant, k));
create table t_fk_kc_setnull (id int, note int, tenant int, k bit varying, constraint fk_kc_setnull foreign key (tenant, k) references t_fk_kc_parent (tenant, k) on delete set null);
-- no ON UPDATE clause: an UPDATE of a referenced key takes the default action, RESTRICT
create table t_fk_kc_restrict (id int, note int, tenant int, k bit varying, constraint fk_kc_restrict foreign key (tenant, k) references t_fk_kc_parent (tenant, k) on delete restrict);
create table t_fk_kc_cascade (id int primary key, note int, tenant int, k bit varying, constraint fk_kc_cascade foreign key (tenant, k) references t_fk_kc_parent (tenant, k) on delete cascade);
-- the grandchild refers to a CASCADE child by its id under RESTRICT
create table t_fk_kc_guard (id int, note int, refid int, constraint fk_kc_guard foreign key (refid) references t_fk_kc_cascade (id) on delete restrict);
-- the view takes the type of its fk column from the first branch, so the first label is cast to VARCHAR(8) to hold the longer label restrict of a later branch, here and in Case 22
create view v_fk_kc_children as select cast('cascade' as varchar(8)) as fk, id, note, tenant, octet_length(k) as k_octets, md5(k) as k_md5 from t_fk_kc_cascade union all select 'restrict', id, note, tenant, octet_length(k), md5(k) from t_fk_kc_restrict union all select 'setnull', id, note, tenant, octet_length(k), md5(k) from t_fk_kc_setnull;
-- every key is in tenant 7: children 11 and 12 hold the key of parent 1, child 21 that of parent 2, children 31 and 32 that of parent 3, and grandchild 41 refers to child 31
insert into t_fk_kc_parent values (1, 101, 7, (select k from t_fk_keys where name = 'ka')), (2, 202, 7, (select k from t_fk_keys where name = 'kb')), (3, 303, 7, (select k from t_fk_keys where name = 'kc'));
insert into t_fk_kc_setnull values (11, 111, 7, (select k from t_fk_keys where name = 'ka')), (12, 112, 7, (select k from t_fk_keys where name = 'ka')), (13, 113, null, null);
insert into t_fk_kc_restrict values (21, 121, 7, (select k from t_fk_keys where name = 'kb'));
insert into t_fk_kc_cascade values (31, 131, 7, (select k from t_fk_keys where name = 'kc')), (32, 132, 7, (select k from t_fk_keys where name = 'kc'));
insert into t_fk_kc_guard values (41, 141, 31);
select id, note, tenant, octet_length(k), md5(k) from t_fk_kc_parent order by id;
select fk, id, note, tenant, k_octets, k_md5 from v_fk_kc_children order by fk, id;
select id, note, refid from t_fk_kc_guard order by id;
select /*+ SELECT_RECORD_INFO */ 'cascade' as tbl, id, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_fk_kc_cascade where t_insid is not null and t_delid is null union all select /*+ SELECT_RECORD_INFO */ 'parent', id, case when mod(t_flags, 16) >= 8 then 1 else 0 end from t_fk_kc_parent where t_insid is not null and t_delid is null union all select /*+ SELECT_RECORD_INFO */ 'restrict', id, case when mod(t_flags, 16) >= 8 then 1 else 0 end from t_fk_kc_restrict where t_insid is not null and t_delid is null union all select /*+ SELECT_RECORD_INFO */ 'setnull', id, case when mod(t_flags, 16) >= 8 then 1 else 0 end from t_fk_kc_setnull where t_insid is not null and t_delid is null order by 1, 2;

evaluate 'Case 19: a child key with another tenant, the DELETE and the key UPDATE of a parent under RESTRICT, and a cascade into a child that a grandchild holds under RESTRICT are rejected with an error and change no row';
-- the parent holds the key ka only in tenant 7
insert into t_fk_kc_setnull values (14, 114, 8, (select k from t_fk_keys where name = 'ka'));
-- child 21 holds the key of parent 2
delete from t_fk_kc_parent where id = 2;
update t_fk_kc_parent set k = (select k from t_fk_keys where name = 'kd') where id = 2;
-- the cascade from parent 3 reaches child 31, which grandchild 41 holds
delete from t_fk_kc_parent where id = 3;
-- the DELETE of parent 1 alone would set the keys of children 11 and 12 to NULL
delete from t_fk_kc_parent where id in (1, 3);
select id, note, tenant, octet_length(k), md5(k) from t_fk_kc_parent order by id;
select fk, id, note, tenant, k_octets, k_md5 from v_fk_kc_children order by fk, id;
select id, note, refid from t_fk_kc_guard order by id;

evaluate 'Case 20: after the grandchild row is deleted, one DELETE sets the keys of the SET NULL children to NULL and deletes the CASCADE children, and ROLLBACK restores them';
delete from t_fk_kc_guard where id = 41;
-- the DELETE, the reads after it and the ROLLBACK run in one transaction, and the reads after the ROLLBACK run in the next one
autocommit off;
delete from t_fk_kc_parent where id in (1, 3);
select id, note, tenant, octet_length(k), md5(k) from t_fk_kc_parent order by id;
select fk, id, note, tenant, k_octets, k_md5 from v_fk_kc_children order by fk, id;
rollback;
select id, note, tenant, octet_length(k), md5(k) from t_fk_kc_parent order by id;
select fk, id, note, tenant, k_octets, k_md5 from v_fk_kc_children order by fk, id;
commit;
autocommit on;

evaluate 'Case 21: the same DELETE commits';
delete from t_fk_kc_parent where id in (1, 3);
select id, note, tenant, octet_length(k), md5(k) from t_fk_kc_parent order by id;
select fk, id, note, tenant, k_octets, k_md5 from v_fk_kc_children order by fk, id;

evaluate 'Case 22: with an INT key and 5107-byte BIT VARYING payloads, a parent, its SET NULL, RESTRICT and CASCADE children and a grandchild go out of row and read back whole';
drop view if exists v_fk_ps_children;
drop table if exists t_fk_ps_guard, t_fk_ps_cascade, t_fk_ps_restrict, t_fk_ps_setnull, t_fk_ps_parent;
create table t_fk_ps_parent (id int, note int, k int, v bit varying, constraint pk_fk_ps_parent primary key (k));
-- no ON DELETE clause in t_fk_ps_setnull and t_fk_ps_restrict: a DELETE of a referenced parent takes the default action, RESTRICT
create table t_fk_ps_setnull (id int, note int, k int, v bit varying, constraint fk_ps_setnull foreign key (k) references t_fk_ps_parent (k) on update set null);
create table t_fk_ps_restrict (id int, note int, k int, v bit varying, constraint fk_ps_restrict foreign key (k) references t_fk_ps_parent (k) on update restrict);
create table t_fk_ps_cascade (id int primary key, note int, k int, v bit varying, constraint fk_ps_cascade foreign key (k) references t_fk_ps_parent (k) on delete cascade);
create table t_fk_ps_guard (id int, note int, refid int, constraint fk_ps_guard foreign key (refid) references t_fk_ps_cascade (id) on delete restrict);
create view v_fk_ps_children as select cast('cascade' as varchar(8)) as fk, id, note, k, octet_length(v) as v_octets, md5(v) as v_md5 from t_fk_ps_cascade union all select 'restrict', id, note, k, octet_length(v), md5(v) from t_fk_ps_restrict union all select 'setnull', id, note, k, octet_length(v), md5(v) from t_fk_ps_setnull;
-- each payload v except that of child 13 is 5107 bytes of BIT VARYING, written as hex text, above the inline target of 4060 bytes by over 1000 bytes, so v moves out of row, and each such row holds another byte
-- child 13 has a NULL key and a 1-byte payload, far below the target
-- children 11 and 12 hold the key of parent 1, child 21 that of parent 2, children 31 and 32 that of parent 3, and grandchild 41 refers to child 31
insert into t_fk_ps_parent values (1, 101, 101, cast(repeat('a1', 5107) as bit varying)), (2, 202, 202, cast(repeat('b2', 5107) as bit varying)), (3, 303, 303, cast(repeat('c3', 5107) as bit varying));
insert into t_fk_ps_setnull values (11, 111, 101, cast(repeat('d4', 5107) as bit varying)), (12, 112, 101, cast(repeat('e5', 5107) as bit varying)), (13, 113, null, X'01');
insert into t_fk_ps_restrict values (21, 121, 202, cast(repeat('f6', 5107) as bit varying));
insert into t_fk_ps_cascade values (31, 131, 303, cast(repeat('17', 5107) as bit varying)), (32, 132, 303, cast(repeat('28', 5107) as bit varying));
insert into t_fk_ps_guard values (41, 141, 31);
select id, note, k, octet_length(v), md5(v) from t_fk_ps_parent order by id;
select fk, id, note, k, v_octets, v_md5 from v_fk_ps_children order by fk, id;
select id, note, refid from t_fk_ps_guard order by id;
select /*+ SELECT_RECORD_INFO */ 'cascade' as tbl, id, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_fk_ps_cascade where t_insid is not null and t_delid is null union all select /*+ SELECT_RECORD_INFO */ 'parent', id, case when mod(t_flags, 16) >= 8 then 1 else 0 end from t_fk_ps_parent where t_insid is not null and t_delid is null union all select /*+ SELECT_RECORD_INFO */ 'restrict', id, case when mod(t_flags, 16) >= 8 then 1 else 0 end from t_fk_ps_restrict where t_insid is not null and t_delid is null union all select /*+ SELECT_RECORD_INFO */ 'setnull', id, case when mod(t_flags, 16) >= 8 then 1 else 0 end from t_fk_ps_setnull where t_insid is not null and t_delid is null order by 1, 2;

evaluate 'Case 23: the DELETE and the key UPDATE of a parent under RESTRICT, a key UPDATE of two parents of which one is under RESTRICT, and a cascade into a child that a grandchild holds are rejected with an error and change no row';
-- child 21 holds the key of parent 2
delete from t_fk_ps_parent where id = 2;
update t_fk_ps_parent set k = 404 where id = 2;
-- the UPDATE of parent 1 alone would set the keys of children 11 and 12 to NULL
update t_fk_ps_parent set k = k + 1000 where id in (1, 2);
-- the cascade from parent 3 reaches child 31, which grandchild 41 holds
delete from t_fk_ps_parent where id = 3;
select id, note, k, octet_length(v), md5(v) from t_fk_ps_parent order by id;
select fk, id, note, k, v_octets, v_md5 from v_fk_ps_children order by fk, id;
select id, note, refid from t_fk_ps_guard order by id;

evaluate 'Case 24: ON UPDATE SET NULL sets the key of the two children of the updated parent to NULL and keeps their payloads, and after the grandchild row is deleted ON DELETE CASCADE deletes the two children of the deleted parent';
update t_fk_ps_parent set k = 404 where id = 1;
select id, note, k, octet_length(v), md5(v) from t_fk_ps_parent order by id;
select fk, id, note, k, v_octets, v_md5 from v_fk_ps_children order by fk, id;
delete from t_fk_ps_guard where id = 41;
delete from t_fk_ps_parent where id = 3;
select id, note, k, octet_length(v), md5(v) from t_fk_ps_parent order by id;
select fk, id, note, k, v_octets, v_md5 from v_fk_ps_children order by fk, id;

drop view v_fk_ks_children, v_fk_kc_children, v_fk_ps_children;
drop table t_fk_ps_guard, t_fk_ps_cascade, t_fk_ps_restrict, t_fk_ps_setnull, t_fk_ps_parent;
drop table t_fk_kc_guard, t_fk_kc_cascade, t_fk_kc_restrict, t_fk_kc_setnull, t_fk_kc_parent;
drop table t_fk_ks_restrict, t_fk_ks_noaction, t_fk_ks_parent;
drop table t_fk_keys;
drop table t_fk_child;
drop table t_fk_parent;
