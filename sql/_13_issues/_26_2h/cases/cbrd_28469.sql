/**
 *  This test case verifies CBRD-28469: a DDL statement stamps created_time and
 *  updated_time on the objects it names, with one server time per statement, and
 *  leaves the times of the other objects as they were.
 *
 *  The times change from run to run, so each case prints 1 or 0 in place of a time
 *  (Cases 1, 2, 3 and 56 also print how many rows they read):
 *    kept      - the time equals the time saved in t_saved before the DDL
 *    changed   - updated_time is later than the time saved in t_saved
 *    same time - two times that one statement wrote are equal
 *  The setup saves the times in t_saved, and a pause of one second follows each
 *  save, so a time a DDL writes differs from every saved time.
 *
 *  Coverage:
 *    Case 1:  CREATE TABLE gives each of 5 tables an updated_time equal to its created_time
 *    Case 2:  CREATE TABLE with 8 hash partitions gives the table and each partition an updated_time equal
 *             to its created_time, and each partition the created_time of the table
 *    Case 3:  CREATE TABLE with an AUTO_INCREMENT PK gives each of 10 tables an updated_time equal to its
 *             created_time, and its PK index and serial the table created_time
 *    Case 4:  CREATE UNIQUE INDEX u_b keeps the created_time and updated_time of index i_a
 *    Case 5:  CREATE UNIQUE INDEX gives u_b a created_time later than that of i_a and changes the updated_time
 *             of the table
 *    Case 6:  DROP INDEX u_b keeps the created_time and updated_time of index i_a
 *    Case 7:  TRUNCATE keeps the times of the index and the updated_time of the table
 *    Case 8:  ALTER INDEX REBUILD keeps the created_time of the index and changes its updated_time
 *    Case 9:  MODIFY of an indexed column keeps the created_time and updated_time of the index
 *    Case 10: CHANGE a a BIGINT of an indexed column keeps the updated_time of the index
 *    Case 11: RENAME TABLE keeps the times of a function index and a filter index
 *    Case 12: REMOVE PARTITIONING keeps the created_time and updated_time of the index
 *    Case 13: COALESCE PARTITION keeps the updated_time of the index
 *    Case 14: CHANGE of the column a function index reads keeps the times of the index
 *    Case 15: TRUNCATE CASCADE keeps the created_time of the parent PK and of the child foreign key
 *    Case 16: ALTER INDEX COMPACT keeps the updated_time of the index and of the table
 *    Case 17: MODIFY a BIGINT changes the updated_time of the table
 *    Case 18: RENAME COLUMN changes the updated_time of the table
 *    Case 19: CHANGE a a2 INT changes the updated_time of the table
 *    Case 20: ALTER COLUMN SET DEFAULT changes the updated_time of the table
 *    Case 21: a column COMMENT changes the updated_time of the table
 *    Case 22: MODIFY to NOT NULL changes the updated_time of the table
 *    Case 23: MODIFY to the same type changes the updated_time of the table
 *    Case 24: COLLATE to the same collation changes the updated_time of the table
 *    Case 25: OWNER TO the same owner changes the updated_time of the table
 *    Case 26: COMMENT with the same comment changes the updated_time of the table
 *    Case 27: AUTO_INCREMENT = 100 changes the table updated_time and keeps the serial updated_time
 *    Case 28: ALTER INDEX COMMENT changes the updated_time of the index and of the table
 *    Case 29: ALTER TABLE RENAME TO changes the updated_time of the renamed table
 *    Case 30: ALTER INDEX REBUILD on a synonym changes the updated_time of the table
 *    Case 31: DROP INDEX on a synonym changes the updated_time of the table
 *    Case 32: ALTER VIEW AS SELECT changes the updated_time of the view
 *    Case 33: CREATE OR REPLACE VIEW keeps the created_time and changes the updated_time
 *    Case 34: PROMOTE PARTITION changes the updated_time of the table and of the promoted class
 *    Case 35: REORGANIZE PARTITION that keeps the name p1 changes the updated_time of p1
 *    Case 36: ANALYZE PARTITION with ADD COLUMN changes the updated_time of the table
 *    Case 37: ADD COLUMN with PROMOTE PARTITION changes the updated_time of the promoted class
 *    Case 38: PROMOTE PARTITION with RENAME TO changes the updated_time of the promoted class
 *    Case 39: PROMOTE and RENAME with 200-character names succeed and stamp the promoted class
 *    Case 40: CALL change_owner changes the updated_time of the table
 *    Case 41: CALL change_owner to the same owner changes the updated_time of the table
 *    Case 42: one RENAME TABLE of two tables gives both the same new updated_time
 *    Case 43: ADD PARTITION gives the new partition the updated_time of its table as created_time
 *    Case 44: CREATE TABLE UNDER keeps the updated_time of the superclass
 *    Case 45: COMMENT on a superclass keeps the updated_time of its subclass
 *    Case 46: OWNER TO keeps the updated_time of the AUTO_INCREMENT serial
 *    Case 47: RENAME COLUMN of the AUTO_INCREMENT column keeps the updated_time of its serial
 *    Case 48: RENAME TABLE keeps the updated_time of the AUTO_INCREMENT serial
 *    Case 49: MODIFY id BIGINT AUTO_INCREMENT raises max_val and keeps the serial updated_time
 *    Case 50: GRANT keeps the updated_time of the table
 *    Case 51: REVOKE keeps the updated_time of the table
 *    Case 52: UPDATE STATISTICS keeps the updated_time of the table
 *    Case 53: CREATE TABLE with a foreign key keeps the updated_time of the referenced table
 *    Case 54: DROP TABLE of a child with a foreign key keeps the updated_time of the referenced table
 *    Case 55: ADD PARTITION keeps the updated_time of the existing partition
 *    Case 56: ANALYZE PARTITION keeps the updated_time of the table and of each partition
 *    Case 57: OWNER TO of a table keeps the created_time and updated_time of its grant
 *    Case 58: OWNER TO of a procedure keeps the created_time and updated_time of its grant
 *    Case 59: OWNER TO that merges two grants keeps the earlier created_time and the later updated_time
 *    Case 60: ADD MEMBERS changes the updated_time of the group and keeps that of the member
 *    Case 61: DROP MEMBERS changes the updated_time of the group and keeps that of the member
 *    Case 62: CALL add_member changes the updated_time of the group and keeps that of the member
 *    Case 63: CALL drop_member changes the updated_time of the group and keeps that of the member
 *    Case 64: CREATE USER GROUPS keeps the updated_time of the group
 *    Case 65: ALTER USER COMMENT changes the updated_time of the user
 *    Case 66: DROP USER of a group keeps the updated_time of its member
 *    Case 67: ALTER SERIAL with the same INCREMENT BY changes the updated_time of the serial
 *    Case 68: ALTER TRIGGER COMMENT changes the updated_time of the trigger
 *    Case 69: ALTER TRIGGER OWNER TO changes the trigger updated_time and keeps that of its action procedure
 *    Case 70: ALTER SERVER CHANGE host changes the updated_time of the server
 *    Case 71: CREATE OR REPLACE PROCEDURE keeps the created_time and changes the updated_time
 *    Case 72: CREATE OR REPLACE SYNONYM keeps the created_time and changes the updated_time
 *    Case 73: change_owner by a user outside DBA is refused as DBA-only and keeps the updated_time
 *    Case 74: change_owner of a partition is refused and keeps the updated_time of the partition
 *    Case 75: ADD COLUMN with PROMOTE of a 230-character name on a table with no partitions is refused
 *             and leaves no column c and the updated_time
 *    Case 76: ADD COLUMN with PROMOTE of a partition p.0 that does not exist is refused
 *             and leaves no column c and the updated_time
 *    Case 77: a failed DDL that a PL/CSQL handler catches keeps the updated_time of the table
 *    Case 78: a PL/CSQL loop that alters, drops and creates one table twice succeeds
 *    Case 79: a deferred trigger that calls change_owner changes the owner and the updated_time
 *    Case 80: an INSERT with ROW_COUNT whose trigger calls change_owner succeeds and stamps the table
 *    Case 81: one CALL that alters two tables gives both the same new updated_time
 *    Case 82: a transaction that read the table sees the new updated_time after its ADD COLUMN
 *    Case 83: ROLLBACK of that ADD COLUMN keeps the updated_time and removes the column
 *    Case 84: a transaction that read the table sees the new updated_time after its change_owner
 *    Case 85: COMMIT of that change_owner keeps the new updated_time
 *    Case 86: ALTER INDEX INVISIBLE changes the updated_time of the index and of the table
 *    Case 87: ALTER INDEX VISIBLE changes the updated_time of the index and of the table
 */

drop view if exists v_alter, v_replace;
drop table if exists t_fk_child, t_fk_new, t_fk_old, t_sub, t_sub2;
drop table if exists t_plain1, t_plain2, t_plain3, t_plain4, t_plain5, t_hash, t_ai_pk1, t_ai_pk2, t_ai_pk3, t_ai_pk4, t_ai_pk5, t_ai_pk6, t_ai_pk7, t_ai_pk8, t_ai_pk9, t_ai_pk10, t_saved, t_add_idx, t_drop_idx, t_trunc, t_rebuild;
drop table if exists t_modify_idx, t_change_idx, t_ridx, t_ridx_r, t_remove_part, t_coalesce, t_fidx_col;
drop table if exists t_fk_parent, t_compact, t_modify, t_rename_col, t_change, t_default, t_col_comment;
drop table if exists t_not_null, t_same_type, t_same_collate, t_same_owner, t_same_comment, t_ai_restart;
drop table if exists t_idx_comment, t_rename, t_renamed, t_syn_rebuild, t_syn_drop, t_view_base;
drop table if exists t_promote, t_promote__p__p0, t_reorg, t_analyze_add, t_add_promote, t_add_promote__p__p0;
drop table if exists t_promote_rename, t_promote_renamed, t_promote_rename__p__p0, t_long, t_long__p__pppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppp, nnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnn;
drop table if exists t_change_owner, t_cho_same, t_pair_a, t_pair_b, t_pair_a2, t_pair_b2, t_add_part;
drop table if exists t_super, t_super2, t_ai_owner, t_ai_rename_col, t_ai_rename, t_ai_renamed, t_ai_modify;
drop table if exists t_grant, t_revoke, t_stats, t_fk_target, t_fk_target2, t_add_part_keep, t_analyze;
drop table if exists t_auth_owner, t_trg_comment, t_trg_owner, t_syn_a, t_syn_b, t_cho_refused, t_cho_part;
drop table if exists t_long_promote, t_dot_promote, t_sp_fail, t_sp_loop, t_deferred, t_deferred_fire;
drop table if exists t_rowcount, t_rowcount_target, t_sp_a, t_sp_b, t_tx_add, t_tx_owner, t_idx_invisible, t_idx_visible;
drop synonym if exists s_rebuild;
drop synonym if exists s_drop;
drop synonym if exists s_replace;
drop serial if exists s_same_inc;
drop server if exists sv_change;

-- 5 tables, not one: without the fix the two times differ by a few ms, so one table can get equal times by chance
evaluate 'Case 1: CREATE TABLE gives each of 5 tables an updated_time equal to its created_time';
create table t_plain1 (a int);
create table t_plain2 (a int);
create table t_plain3 (a int);
create table t_plain4 (a int);
create table t_plain5 (a int);
select class_name, if (updated_time = created_time, 1, 0) updated_is_created
  from db_class
 where class_name in ('t_plain1', 't_plain2', 't_plain3', 't_plain4', 't_plain5') and owner_name = 'DBA'
 order by class_name;
select count (*)
  from db_class
 where class_name in ('t_plain1', 't_plain2', 't_plain3', 't_plain4', 't_plain5') and owner_name = 'DBA';

evaluate 'Case 2: CREATE TABLE with 8 hash partitions gives the table and each partition an updated_time equal to its created_time, and each partition the created_time of the table';
create table t_hash (a int) partition by hash (a) partitions 8;
select class_name, if (updated_time = created_time, 1, 0) updated_is_created,
       if (created_time = (select created_time from db_class where class_name = 't_hash' and owner_name = 'DBA'), 1, 0) created_is_table
  from db_class
 where class_name = 't_hash' or class_name in (select partition_class_name from db_partition where class_name = 't_hash')
 order by class_name;
select count (*)
  from db_class
 where class_name = 't_hash' or class_name in (select partition_class_name from db_partition where class_name = 't_hash');

-- 10 tables, not one: without the fix the two times differ by a few ms, so one table can get equal times by chance
evaluate 'Case 3: CREATE TABLE with an AUTO_INCREMENT PK gives each of 10 tables an updated_time equal to its created_time, and its PK index and serial the created_time of the table';
create table t_ai_pk1 (id int auto_increment primary key);
create table t_ai_pk2 (id int auto_increment primary key);
create table t_ai_pk3 (id int auto_increment primary key);
create table t_ai_pk4 (id int auto_increment primary key);
create table t_ai_pk5 (id int auto_increment primary key);
create table t_ai_pk6 (id int auto_increment primary key);
create table t_ai_pk7 (id int auto_increment primary key);
create table t_ai_pk8 (id int auto_increment primary key);
create table t_ai_pk9 (id int auto_increment primary key);
create table t_ai_pk10 (id int auto_increment primary key);
select c.class_name, if (c.updated_time = c.created_time, 1, 0) updated_is_created,
       if (i.created_time = c.created_time, 1, 0) pk_created_is_table,
       if (x.created_time = c.created_time, 1, 0) serial_created_is_table
  from _db_class c, _db_index i, _db_serial x
 where c.class_name in ('t_ai_pk1', 't_ai_pk2', 't_ai_pk3', 't_ai_pk4', 't_ai_pk5', 't_ai_pk6', 't_ai_pk7', 't_ai_pk8', 't_ai_pk9', 't_ai_pk10')
   and c.owner.name = 'DBA' and i.class_of = c and i.is_primary_key = 1 and x.class_name = c.class_name
 order by c.class_name;
select count (*)
  from _db_class c, _db_index i, _db_serial x
 where c.class_name in ('t_ai_pk1', 't_ai_pk2', 't_ai_pk3', 't_ai_pk4', 't_ai_pk5', 't_ai_pk6', 't_ai_pk7', 't_ai_pk8', 't_ai_pk9', 't_ai_pk10')
   and c.owner.name = 'DBA' and i.class_of = c and i.is_primary_key = 1 and x.class_name = c.class_name;

create user u_other;
create user u_table_grantee;
create user u_proc_grantee;
create user u_merge_owner;
create user u_merge_grantor;
create user u_merge_grantee;
create user g_add;
create user u_add_member;
create user g_drop;
create user u_drop_member;
alter user g_drop add members u_drop_member;
create user g_call_add;
create user u_call_add;
create user g_call_drop;
create user u_call_drop;
alter user g_call_drop add members u_call_drop;
create user g_groups;
create user u_comment;
create user g_dropped;
create user u_of_dropped;
alter user g_dropped add members u_of_dropped;

create table t_add_idx (a int, b int);
create index i_a on t_add_idx (a);
-- for Case 6: u_b is listed before i_a
create table t_drop_idx (a int, b int);
create unique index u_b on t_drop_idx (b);
create table t_trunc (a int);
create index i_trunc on t_trunc (a);
insert into t_trunc values (1);
create table t_rebuild (a int);
create index i_rebuild on t_rebuild (a);
create table t_modify_idx (a int);
create index i_modify on t_modify_idx (a);
create table t_change_idx (a int);
create index i_change on t_change_idx (a);
create table t_ridx (a int, b varchar (10));
create index fi on t_ridx (lower (b));
create index fl on t_ridx (a) where a > 0;
create table t_remove_part (a int) partition by hash (a) partitions 2;
create index i_remove on t_remove_part (a);
create table t_coalesce (a int) partition by hash (a) partitions 3;
create index i_coalesce on t_coalesce (a);
create table t_fidx_col (a int, w varchar (10));
create index fi_w on t_fidx_col (lower (w));
create table t_fk_parent (id int primary key);
create table t_fk_child (a int, constraint fk_child foreign key (a) references t_fk_parent (id) on delete cascade);
create table t_compact (a int);
create index i_compact on t_compact (a);

create table t_modify (a int, b int);
create table t_rename_col (a int, b int);
create table t_change (a int);
create table t_default (a int);
create table t_col_comment (a int);
create table t_not_null (a int);
create table t_same_type (a int);
create table t_same_collate (a varchar (10)) collate utf8_bin;
create table t_same_owner (a int);
create table t_same_comment (a int) comment = 'c';
create table t_ai_restart (id int auto_increment);
create table t_idx_comment (a int);
create index i_comment on t_idx_comment (a);
-- for Cases 86 and 87: one table each, so the second ALTER INDEX cannot pass on the stamp of the first
create table t_idx_invisible (a int);
create index i_invisible on t_idx_invisible (a);
create table t_idx_visible (a int);
create index i_visible on t_idx_visible (a) invisible;
create table t_rename (a int);
create table t_syn_rebuild (a int);
create index i_syn_rebuild on t_syn_rebuild (a);
create synonym s_rebuild for t_syn_rebuild;
create table t_syn_drop (a int);
create index i_syn_drop on t_syn_drop (a);
create synonym s_drop for t_syn_drop;
create table t_view_base (a int, b int);
create view v_alter as select a from t_view_base;
create view v_replace as select 1 a;
create table t_promote (a int) partition by range (a) (partition p0 values less than (10), partition p1 values less than (20));
create table t_reorg (a int) partition by range (a) (partition p0 values less than (10), partition p1 values less than (20));
create table t_analyze_add (a int) partition by hash (a) partitions 2;
create table t_add_promote (a int) partition by range (a) (partition p0 values less than (10), partition p1 values less than (20));
create table t_promote_rename (a int) partition by range (a) (partition p0 values less than (10), partition p1 values less than (20));
create table t_long (a int) partition by range (a) (partition pppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppp values less than (10), partition q1 values less than (20));
create table t_change_owner (a int);
create table t_cho_same (a int);
create table t_pair_a (a int);
create table t_pair_b (a int);
create table t_add_part (a int) partition by range (a) (partition p0 values less than (10));

create table t_super (a int);
create table t_super2 (a int) comment = 'x';
create table t_sub2 under t_super2;
create table t_ai_owner (id int auto_increment);
create table t_ai_rename_col (x int auto_increment);
create table t_ai_rename (id int auto_increment);
create table t_ai_modify (id int auto_increment);
create table t_grant (a int);
create table t_revoke (a int);
grant select on t_revoke to u_other;
create table t_stats (a int);
insert into t_stats values (1), (2), (3);
create table t_fk_target (id int primary key);
create table t_fk_target2 (id int primary key);
create table t_fk_old (a int, constraint fk_old foreign key (a) references t_fk_target2 (id));
create table t_add_part_keep (a int) partition by range (a) (partition p0 values less than (10));
create table t_analyze (a int) partition by range (a) (partition p0 values less than (10), partition p1 values less than (20));
create table t_auth_owner (a int);
grant select on t_auth_owner to u_table_grantee;
create procedure p_auth_owner () as language java name 'X.p()';
grant execute on procedure p_auth_owner to u_proc_grantee;
-- for Case 59: the first of the two grants to u_merge_grantee
create table u_merge_owner.t_merge (a int);
--+ holdcas on;
call login ('u_merge_owner', '') on class db_user;
grant select on t_merge to u_merge_grantor with grant option;
grant select on t_merge to u_merge_grantee;
call login ('dba', '') on class db_user;
--+ holdcas off;

create serial s_same_inc increment by 1;
create table t_trg_comment (id int);
create trigger tr_comment before insert on t_trg_comment execute print 'x';
create table t_trg_owner (id int);
create trigger tr_owner before insert on t_trg_owner execute begin null; end;
create server sv_change (host = 'localhost', port = 33000, dbname = x, user = dba, password = '');
create procedure p_replace () as language java name 'X.p()';
create table t_syn_a (a int);
create table t_syn_b (a int);
create synonym s_replace for t_syn_a;

create table t_cho_refused (a int);
create table t_cho_part (a int) partition by hash (a) partitions 2;
create table t_long_promote (a int);
create table t_dot_promote (a int) partition by range (a) (partition p0 values less than (10), partition p1 values less than (20));

create table t_sp_fail (a int);
create or replace procedure p_sp_fail () as begin execute immediate 'alter table t_sp_fail add column a int'; exception when others then null; end;
create table t_sp_loop (a int);
create or replace procedure p_sp_loop () as
begin
  for i in 1 .. 2 loop
    execute immediate 'alter table t_sp_loop comment = ''x''';
    execute immediate 'drop table if exists t_sp_loop';
    execute immediate 'create table t_sp_loop (a int) comment ''y' || i || '''';
  end loop;
end;
create table t_deferred (a int);
create table t_deferred_fire (a int);
create trigger tr_deferred deferred insert on t_deferred_fire execute call change_owner ('dba.t_deferred', 'u_other') on class db_root;
create table t_rowcount (a int);
create table t_rowcount_target (a int);
create trigger tr_rowcount after insert on t_rowcount execute call change_owner ('dba.t_rowcount_target', 'dba') on class db_root;
create table t_sp_a (a int);
create table t_sp_b (a int);
create or replace procedure p_sp_two () as
begin
  execute immediate 'alter table t_sp_a comment = ''x''';
  execute immediate 'alter table t_sp_b comment = ''x''';
end;
create table t_tx_add (a int);
create table t_tx_owner (a int);

create table t_saved (kind varchar (16), name varchar (255), created_time datetime, updated_time datetime);
insert into t_saved select 'class', class_name, created_time, updated_time
  from db_class
 where owner_name = 'DBA'
   and class_name in ('t_trunc', 't_compact', 't_modify', 't_rename_col', 't_change', 't_default', 't_col_comment',
                      't_not_null', 't_same_type', 't_same_collate', 't_same_owner', 't_same_comment', 't_ai_restart',
                      't_idx_comment', 't_rename', 't_syn_rebuild', 't_syn_drop', 'v_alter', 'v_replace',
                      't_promote', 't_promote__p__p0', 't_reorg__p__p1', 't_analyze_add', 't_add_promote__p__p0',
                      't_promote_rename__p__p0',
                      't_long__p__pppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppp',
                      't_change_owner', 't_cho_same', 't_pair_a', 't_super', 't_sub2', 't_grant', 't_revoke', 't_stats',
                      't_fk_target', 't_fk_target2', 't_add_part_keep__p__p0', 't_analyze', 't_analyze__p__p0',
                      't_analyze__p__p1', 't_cho_refused', 't_cho_part__p__p0', 't_long_promote', 't_dot_promote',
                      't_sp_fail', 't_deferred', 't_rowcount_target', 't_sp_a', 't_tx_add', 't_tx_owner', 't_add_idx',
                      't_idx_invisible', 't_idx_visible');
insert into t_saved select 'index', class_name || '.' || index_name, created_time, updated_time
  from db_index
 where owner_name = 'DBA'
   and class_name in ('t_add_idx', 't_trunc', 't_rebuild', 't_modify_idx', 't_change_idx', 't_ridx', 't_remove_part',
                      't_coalesce', 't_fidx_col', 't_fk_parent', 't_fk_child', 't_compact', 't_idx_comment',
                      't_idx_invisible', 't_idx_visible');
insert into t_saved select 'serial', name, created_time, updated_time
  from _db_serial
 where owner.name = 'DBA'
   and name in ('t_ai_restart_ai_id', 't_ai_owner_ai_id', 't_ai_rename_col_ai_x', 't_ai_rename_ai_id',
                't_ai_modify_ai_id', 's_same_inc');
insert into t_saved select 'user', name, created_time, updated_time
  from _db_user
 where name in ('G_ADD', 'U_ADD_MEMBER', 'G_DROP', 'U_DROP_MEMBER', 'G_CALL_ADD', 'U_CALL_ADD', 'G_CALL_DROP',
                'U_CALL_DROP', 'G_GROUPS', 'U_COMMENT', 'U_OF_DROPPED');
insert into t_saved select 'trigger', name, created_time, updated_time
  from _db_trigger where owner.name = 'DBA' and name in ('tr_comment', 'tr_owner');
insert into t_saved select 'procedure', sp_name, created_time, updated_time
  from _db_stored_procedure where owner.name = 'DBA' and sp_name = 'p_replace';
insert into t_saved select 'trsp', x.name, p.created_time, p.updated_time
  from _db_trigger x, _db_stored_procedure p where x.owner.name = 'DBA' and x.name = 'tr_owner' and p.unique_name = x.action_block_sp;
insert into t_saved select 'synonym', name, created_time, updated_time
  from _db_synonym where owner.name = 'DBA' and name = 's_replace';
insert into t_saved select 'server', link_name, created_time, updated_time
  from _db_server where owner.name = 'DBA' and link_name = 'sv_change';

-- the pause makes every time the statements below write differ from the saved times
select sleep (1) from db_root;

-- for Case 59: the second grant of u_merge_grantee, a second later than the first
--+ holdcas on;
call login ('u_merge_grantor', '') on class db_user;
grant select on u_merge_owner.t_merge to u_merge_grantee;
call login ('dba', '') on class db_user;
--+ holdcas off;
-- for Case 6: i_a is created a second later than u_b
create index i_a on t_drop_idx (a);
insert into t_saved select 'index', class_name || '.' || index_name, created_time, updated_time
  from db_index where owner_name = 'DBA' and class_name = 't_drop_idx' and index_name = 'i_a';
insert into t_saved select 'auth', grantee.name, created_time, updated_time
  from _db_auth where grantee.name in ('U_TABLE_GRANTEE', 'U_PROC_GRANTEE', 'U_MERGE_GRANTEE');

-- the pause makes the OWNER TO of Case 59 and the DROP INDEX of Case 6 differ from the times saved above
select sleep (1) from db_root;

evaluate 'Case 4: CREATE UNIQUE INDEX u_b keeps the created_time and updated_time of index i_a';
create unique index u_b on t_add_idx (b);
select d.index_name, if (d.created_time = s.created_time, 1, 0) created_kept, if (d.updated_time = s.updated_time, 1, 0) updated_kept
  from db_index d, t_saved s
 where d.class_name = 't_add_idx' and d.index_name = 'i_a' and s.kind = 'index' and s.name = 't_add_idx.i_a';

-- Case 5 reads the u_b that Case 4 created
evaluate 'Case 5: CREATE UNIQUE INDEX gives u_b a created_time later than that of i_a and changes the updated_time of the table';
select d.index_name, if (d.created_time > s.created_time, 1, 0) created_after_i_a
  from db_index d, t_saved s
 where d.class_name = 't_add_idx' and d.index_name = 'u_b' and s.kind = 'index' and s.name = 't_add_idx.i_a';
select c.class_name, if (c.updated_time > s.updated_time, 1, 0) updated_changed
  from db_class c, t_saved s where c.class_name = 't_add_idx' and s.kind = 'class' and s.name = c.class_name;

evaluate 'Case 6: DROP INDEX u_b keeps the created_time and updated_time of index i_a';
drop index u_b on t_drop_idx;
select d.index_name, if (d.created_time = s.created_time, 1, 0) created_kept, if (d.updated_time = s.updated_time, 1, 0) updated_kept
  from db_index d, t_saved s
 where d.class_name = 't_drop_idx' and d.index_name = 'i_a' and s.kind = 'index' and s.name = 't_drop_idx.i_a';

evaluate 'Case 7: TRUNCATE keeps the created_time and updated_time of the index and the updated_time of the table';
truncate table t_trunc;
select d.index_name, if (d.created_time = s.created_time, 1, 0) index_created_kept,
       if (d.updated_time = s.updated_time, 1, 0) index_updated_kept,
       if (c.updated_time = sc.updated_time, 1, 0) table_updated_kept
  from db_index d, t_saved s, db_class c, t_saved sc
 where d.class_name = 't_trunc' and d.index_name = 'i_trunc' and s.kind = 'index' and s.name = 't_trunc.i_trunc'
   and c.class_name = 't_trunc' and sc.kind = 'class' and sc.name = c.class_name;

evaluate 'Case 8: ALTER INDEX REBUILD keeps the created_time of the index and changes its updated_time';
alter index i_rebuild on t_rebuild rebuild;
select d.index_name, if (d.created_time = s.created_time, 1, 0) created_kept, if (d.updated_time > s.updated_time, 1, 0) updated_changed
  from db_index d, t_saved s
 where d.class_name = 't_rebuild' and d.index_name = 'i_rebuild' and s.kind = 'index' and s.name = 't_rebuild.i_rebuild';

evaluate 'Case 9: MODIFY of an indexed column keeps the created_time and updated_time of the index';
alter table t_modify_idx modify a bigint;
select d.index_name, if (d.created_time = s.created_time, 1, 0) created_kept, if (d.updated_time = s.updated_time, 1, 0) updated_kept
  from db_index d, t_saved s
 where d.class_name = 't_modify_idx' and d.index_name = 'i_modify' and s.kind = 'index' and s.name = 't_modify_idx.i_modify';

evaluate 'Case 10: CHANGE a a BIGINT of an indexed column keeps the updated_time of the index';
alter table t_change_idx change a a bigint;
select d.index_name, if (d.updated_time = s.updated_time, 1, 0) updated_kept
  from db_index d, t_saved s
 where d.class_name = 't_change_idx' and d.index_name = 'i_change' and s.kind = 'index' and s.name = 't_change_idx.i_change';

evaluate 'Case 11: RENAME TABLE keeps the created_time and updated_time of the function index fi and the filter index fl';
rename table t_ridx to t_ridx_r;
select d.index_name, if (d.created_time = s.created_time, 1, 0) created_kept, if (d.updated_time = s.updated_time, 1, 0) updated_kept
  from db_index d, t_saved s
 where d.class_name = 't_ridx_r' and s.kind = 'index' and s.name = 't_ridx.' || d.index_name
 order by d.index_name;

evaluate 'Case 12: REMOVE PARTITIONING keeps the created_time and updated_time of the index';
alter table t_remove_part remove partitioning;
select d.index_name, if (d.created_time = s.created_time, 1, 0) created_kept, if (d.updated_time = s.updated_time, 1, 0) updated_kept
  from db_index d, t_saved s
 where d.class_name = 't_remove_part' and d.index_name = 'i_remove' and s.kind = 'index' and s.name = 't_remove_part.i_remove';

evaluate 'Case 13: COALESCE PARTITION keeps the updated_time of the index';
alter table t_coalesce coalesce partition 1;
select d.index_name, if (d.updated_time = s.updated_time, 1, 0) updated_kept
  from db_index d, t_saved s
 where d.class_name = 't_coalesce' and d.index_name = 'i_coalesce' and s.kind = 'index' and s.name = 't_coalesce.i_coalesce';

evaluate 'Case 14: CHANGE w w2 of the column the function index reads keeps the created_time and updated_time of the index';
alter table t_fidx_col change w w2 varchar (10);
select d.index_name, if (d.created_time = s.created_time, 1, 0) created_kept, if (d.updated_time = s.updated_time, 1, 0) updated_kept
  from db_index d, t_saved s
 where d.class_name = 't_fidx_col' and d.index_name = 'fi_w' and s.kind = 'index' and s.name = 't_fidx_col.fi_w';

evaluate 'Case 15: TRUNCATE CASCADE of the parent keeps the created_time of the primary key of the parent and of the foreign key of the child';
truncate table t_fk_parent cascade;
select d.index_name, if (d.created_time = s.created_time, 1, 0) created_kept
  from db_index d, t_saved s
 where d.class_name = 't_fk_parent' and d.is_primary_key = 'YES' and s.kind = 'index' and s.name = d.class_name || '.' || d.index_name;
select d.index_name, if (d.created_time = s.created_time, 1, 0) created_kept
  from db_index d, t_saved s
 where d.class_name = 't_fk_child' and d.index_name = 'fk_child' and s.kind = 'index' and s.name = 't_fk_child.fk_child';

evaluate 'Case 16: ALTER INDEX COMPACT keeps the updated_time of the index and of the table';
alter index i_compact on t_compact compact;
select d.index_name, if (d.updated_time = s.updated_time, 1, 0) index_updated_kept, if (c.updated_time = sc.updated_time, 1, 0) table_updated_kept
  from db_index d, t_saved s, db_class c, t_saved sc
 where d.class_name = 't_compact' and d.index_name = 'i_compact' and s.kind = 'index' and s.name = 't_compact.i_compact'
   and c.class_name = 't_compact' and sc.kind = 'class' and sc.name = c.class_name;

evaluate 'Case 17: MODIFY a BIGINT changes the updated_time of the table';
alter table t_modify modify a bigint;
select c.class_name, if (c.updated_time > s.updated_time, 1, 0) updated_changed
  from db_class c, t_saved s where c.class_name = 't_modify' and s.kind = 'class' and s.name = c.class_name;

evaluate 'Case 18: RENAME COLUMN changes the updated_time of the table';
alter table t_rename_col rename column b as b2;
select c.class_name, if (c.updated_time > s.updated_time, 1, 0) updated_changed
  from db_class c, t_saved s where c.class_name = 't_rename_col' and s.kind = 'class' and s.name = c.class_name;

evaluate 'Case 19: CHANGE a a2 INT changes the updated_time of the table';
alter table t_change change a a2 int;
select c.class_name, if (c.updated_time > s.updated_time, 1, 0) updated_changed
  from db_class c, t_saved s where c.class_name = 't_change' and s.kind = 'class' and s.name = c.class_name;

evaluate 'Case 20: ALTER COLUMN SET DEFAULT changes the updated_time of the table';
alter table t_default alter column a set default 1;
select c.class_name, if (c.updated_time > s.updated_time, 1, 0) updated_changed
  from db_class c, t_saved s where c.class_name = 't_default' and s.kind = 'class' and s.name = c.class_name;

evaluate 'Case 21: a column COMMENT changes the updated_time of the table';
alter table t_col_comment modify a int comment 'x';
select c.class_name, if (c.updated_time > s.updated_time, 1, 0) updated_changed
  from db_class c, t_saved s where c.class_name = 't_col_comment' and s.kind = 'class' and s.name = c.class_name;

evaluate 'Case 22: MODIFY to NOT NULL changes the updated_time of the table';
alter table t_not_null modify a int not null;
select c.class_name, if (c.updated_time > s.updated_time, 1, 0) updated_changed
  from db_class c, t_saved s where c.class_name = 't_not_null' and s.kind = 'class' and s.name = c.class_name;

evaluate 'Case 23: MODIFY to the same type changes the updated_time of the table';
alter table t_same_type modify a int;
select c.class_name, if (c.updated_time > s.updated_time, 1, 0) updated_changed
  from db_class c, t_saved s where c.class_name = 't_same_type' and s.kind = 'class' and s.name = c.class_name;

evaluate 'Case 24: COLLATE to the same collation changes the updated_time of the table';
alter table t_same_collate collate utf8_bin;
select c.class_name, if (c.updated_time > s.updated_time, 1, 0) updated_changed
  from db_class c, t_saved s where c.class_name = 't_same_collate' and s.kind = 'class' and s.name = c.class_name;

evaluate 'Case 25: OWNER TO the same owner changes the updated_time of the table';
alter table t_same_owner owner to dba;
select c.class_name, if (c.updated_time > s.updated_time, 1, 0) updated_changed
  from db_class c, t_saved s where c.class_name = 't_same_owner' and s.kind = 'class' and s.name = c.class_name;

evaluate 'Case 26: COMMENT with the same comment changes the updated_time of the table';
alter table t_same_comment comment = 'c';
select c.class_name, if (c.updated_time > s.updated_time, 1, 0) updated_changed
  from db_class c, t_saved s where c.class_name = 't_same_comment' and s.kind = 'class' and s.name = c.class_name;

evaluate 'Case 27: AUTO_INCREMENT = 100 changes the updated_time of the table and keeps that of its serial';
alter table t_ai_restart auto_increment = 100;
select c.class_name, if (c.updated_time > s.updated_time, 1, 0) table_updated_changed,
       if (x.updated_time = sx.updated_time, 1, 0) serial_updated_kept
  from db_class c, t_saved s, _db_serial x, t_saved sx
 where c.class_name = 't_ai_restart' and s.kind = 'class' and s.name = c.class_name
   and x.class_name = 't_ai_restart' and sx.kind = 'serial' and sx.name = x.name;

evaluate 'Case 28: ALTER INDEX COMMENT changes the updated_time of the index and of the table';
alter index i_comment on t_idx_comment comment 'c';
select d.index_name, if (d.updated_time > s.updated_time, 1, 0) updated_changed
  from db_index d, t_saved s
 where d.class_name = 't_idx_comment' and d.index_name = 'i_comment' and s.kind = 'index' and s.name = 't_idx_comment.i_comment';
select c.class_name, if (c.updated_time > s.updated_time, 1, 0) updated_changed
  from db_class c, t_saved s where c.class_name = 't_idx_comment' and s.kind = 'class' and s.name = c.class_name;

evaluate 'Case 29: ALTER TABLE RENAME TO changes the updated_time of the renamed table';
alter table t_rename rename to t_renamed;
select c.class_name, if (c.updated_time > s.updated_time, 1, 0) updated_changed
  from db_class c, t_saved s where c.class_name = 't_renamed' and s.kind = 'class' and s.name = 't_rename';

evaluate 'Case 30: ALTER INDEX REBUILD on a synonym changes the updated_time of the table';
alter index i_syn_rebuild on s_rebuild rebuild;
select c.class_name, if (c.updated_time > s.updated_time, 1, 0) updated_changed
  from db_class c, t_saved s where c.class_name = 't_syn_rebuild' and s.kind = 'class' and s.name = c.class_name;

evaluate 'Case 31: DROP INDEX on a synonym changes the updated_time of the table';
drop index i_syn_drop on s_drop;
select c.class_name, if (c.updated_time > s.updated_time, 1, 0) updated_changed
  from db_class c, t_saved s where c.class_name = 't_syn_drop' and s.kind = 'class' and s.name = c.class_name;

evaluate 'Case 32: ALTER VIEW AS SELECT changes the updated_time of the view';
alter view v_alter as select a + 1 as a from t_view_base;
select c.class_name, if (c.updated_time > s.updated_time, 1, 0) updated_changed
  from db_class c, t_saved s where c.class_name = 'v_alter' and s.kind = 'class' and s.name = c.class_name;

evaluate 'Case 33: CREATE OR REPLACE VIEW keeps the created_time and changes the updated_time of the view';
create or replace view v_replace as select 2 a;
select c.class_name, if (c.created_time = s.created_time, 1, 0) created_kept, if (c.updated_time > s.updated_time, 1, 0) updated_changed
  from db_class c, t_saved s where c.class_name = 'v_replace' and s.kind = 'class' and s.name = c.class_name;

evaluate 'Case 34: PROMOTE PARTITION changes the updated_time of the table and of the promoted class';
alter table t_promote promote partition p0;
select c.class_name, if (c.updated_time > s.updated_time, 1, 0) updated_changed
  from db_class c, t_saved s
 where c.class_name in ('t_promote', 't_promote__p__p0') and s.kind = 'class' and s.name = c.class_name
 order by c.class_name;

evaluate 'Case 35: REORGANIZE PARTITION that keeps the name p1 changes the updated_time of p1';
alter table t_reorg reorganize partition p1 into (partition p1 values less than (15), partition p2 values less than (20));
select c.class_name, if (c.updated_time > s.updated_time, 1, 0) updated_changed
  from db_class c, t_saved s where c.class_name = 't_reorg__p__p1' and s.kind = 'class' and s.name = c.class_name;

evaluate 'Case 36: ANALYZE PARTITION with ADD COLUMN changes the updated_time of the table';
alter table t_analyze_add analyze partition, add column c int;
select c.class_name, if (c.updated_time > s.updated_time, 1, 0) updated_changed
  from db_class c, t_saved s where c.class_name = 't_analyze_add' and s.kind = 'class' and s.name = c.class_name;

evaluate 'Case 37: ADD COLUMN with PROMOTE PARTITION changes the updated_time of the promoted class';
alter table t_add_promote add column c int, promote partition p0;
select c.class_name, if (c.updated_time > s.updated_time, 1, 0) updated_changed
  from db_class c, t_saved s where c.class_name = 't_add_promote__p__p0' and s.kind = 'class' and s.name = c.class_name;

evaluate 'Case 38: PROMOTE PARTITION with RENAME TO changes the updated_time of the promoted class';
alter table t_promote_rename promote partition p0, rename to t_promote_renamed;
select c.class_name, if (c.updated_time > s.updated_time, 1, 0) updated_changed
  from db_class c, t_saved s where c.class_name = 't_promote_rename__p__p0' and s.kind = 'class' and s.name = c.class_name;

evaluate 'Case 39: PROMOTE of a 200-character partition name with RENAME TO a 200-character name succeeds and changes the updated_time of the promoted class';
alter table t_long promote partition pppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppp, rename to nnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnn;
select length (c.class_name) name_length, if (c.updated_time > s.updated_time, 1, 0) updated_changed
  from db_class c, t_saved s where c.class_name = 't_long__p__pppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppp' and s.kind = 'class' and s.name = c.class_name;

evaluate 'Case 40: CALL change_owner changes the updated_time of the table';
call change_owner ('dba.t_change_owner', 'u_other') on class db_root;
select c.class_name, c.owner_name, if (c.updated_time > s.updated_time, 1, 0) updated_changed
  from db_class c, t_saved s where c.class_name = 't_change_owner' and s.kind = 'class' and s.name = c.class_name;

evaluate 'Case 41: CALL change_owner to the same owner changes the updated_time of the table';
call change_owner ('dba.t_cho_same', 'dba') on class db_root;
select c.class_name, if (c.updated_time > s.updated_time, 1, 0) updated_changed
  from db_class c, t_saved s where c.class_name = 't_cho_same' and s.kind = 'class' and s.name = c.class_name;

evaluate 'Case 42: one RENAME TABLE of two tables gives both the same new updated_time';
rename table t_pair_a to t_pair_a2, t_pair_b to t_pair_b2;
select if (a.updated_time > s.updated_time, 1, 0) updated_changed, if (a.updated_time = b.updated_time, 1, 0) same_updated
  from db_class a, db_class b, t_saved s
 where a.class_name = 't_pair_a2' and b.class_name = 't_pair_b2' and s.kind = 'class' and s.name = 't_pair_a';

evaluate 'Case 43: ADD PARTITION gives the new partition the updated_time of its table as created_time';
alter table t_add_part add partition (partition p1 values less than (20));
select p.partition_name, if (p.created_time = t.updated_time, 1, 0) created_is_table_updated
  from db_partition p, db_class t
 where p.class_name = 't_add_part' and p.partition_name = 'p1' and t.class_name = p.class_name and t.owner_name = p.owner_name;

evaluate 'Case 44: CREATE TABLE UNDER keeps the updated_time of the superclass';
create table t_sub under t_super;
select c.class_name, if (c.updated_time = s.updated_time, 1, 0) updated_kept
  from db_class c, t_saved s where c.class_name = 't_super' and s.kind = 'class' and s.name = c.class_name;

evaluate 'Case 45: COMMENT on a superclass keeps the updated_time of its subclass';
alter table t_super2 comment = 'c';
select c.class_name, if (c.updated_time = s.updated_time, 1, 0) updated_kept
  from db_class c, t_saved s where c.class_name = 't_sub2' and s.kind = 'class' and s.name = c.class_name;

evaluate 'Case 46: OWNER TO keeps the updated_time of the AUTO_INCREMENT serial';
alter table t_ai_owner owner to u_other;
select x.name, if (x.updated_time = s.updated_time, 1, 0) updated_kept
  from _db_serial x, t_saved s where x.class_name = 't_ai_owner' and s.kind = 'serial' and s.name = x.name;

evaluate 'Case 47: RENAME COLUMN of the AUTO_INCREMENT column keeps the updated_time of its serial';
alter table t_ai_rename_col rename column x as x2;
select x.name, if (x.updated_time = s.updated_time, 1, 0) updated_kept
  from _db_serial x, t_saved s where x.class_name = 't_ai_rename_col' and s.kind = 'serial' and s.name = 't_ai_rename_col_ai_x';

evaluate 'Case 48: RENAME TABLE keeps the updated_time of the AUTO_INCREMENT serial';
rename table t_ai_rename to t_ai_renamed;
select x.name, if (x.updated_time = s.updated_time, 1, 0) updated_kept
  from _db_serial x, t_saved s where x.class_name = 't_ai_renamed' and s.kind = 'serial' and s.name = 't_ai_rename_ai_id';

evaluate 'Case 49: MODIFY id BIGINT AUTO_INCREMENT raises max_val past the INT maximum and keeps the updated_time of the serial';
alter table t_ai_modify modify id bigint auto_increment;
select x.name, if (x.max_val > 2147483647, 1, 0) max_val_raised, if (x.updated_time = s.updated_time, 1, 0) updated_kept
  from _db_serial x, t_saved s where x.class_name = 't_ai_modify' and s.kind = 'serial' and s.name = x.name;

evaluate 'Case 50: GRANT keeps the updated_time of the table';
grant select on t_grant to u_other;
select c.class_name, if (c.updated_time = s.updated_time, 1, 0) updated_kept
  from db_class c, t_saved s where c.class_name = 't_grant' and s.kind = 'class' and s.name = c.class_name;

evaluate 'Case 51: REVOKE keeps the updated_time of the table';
revoke select on t_revoke from u_other;
select c.class_name, if (c.updated_time = s.updated_time, 1, 0) updated_kept
  from db_class c, t_saved s where c.class_name = 't_revoke' and s.kind = 'class' and s.name = c.class_name;

evaluate 'Case 52: UPDATE STATISTICS keeps the updated_time of the table';
update statistics on t_stats;
select c.class_name, if (c.updated_time = s.updated_time, 1, 0) updated_kept
  from db_class c, t_saved s where c.class_name = 't_stats' and s.kind = 'class' and s.name = c.class_name;

evaluate 'Case 53: CREATE TABLE with a foreign key keeps the updated_time of the referenced table';
create table t_fk_new (a int, constraint fk_new foreign key (a) references t_fk_target (id));
select c.class_name, if (c.updated_time = s.updated_time, 1, 0) updated_kept
  from db_class c, t_saved s where c.class_name = 't_fk_target' and s.kind = 'class' and s.name = c.class_name;

evaluate 'Case 54: DROP TABLE of a child with a foreign key keeps the updated_time of the referenced table';
drop table t_fk_old;
select c.class_name, if (c.updated_time = s.updated_time, 1, 0) updated_kept
  from db_class c, t_saved s where c.class_name = 't_fk_target2' and s.kind = 'class' and s.name = c.class_name;

evaluate 'Case 55: ADD PARTITION keeps the updated_time of the existing partition p0';
alter table t_add_part_keep add partition (partition p1 values less than (20));
select c.class_name, if (c.updated_time = s.updated_time, 1, 0) updated_kept
  from db_class c, t_saved s where c.class_name = 't_add_part_keep__p__p0' and s.kind = 'class' and s.name = c.class_name;

evaluate 'Case 56: ANALYZE PARTITION keeps the updated_time of the table and of each partition';
alter table t_analyze analyze partition;
select c.class_name, if (c.updated_time = s.updated_time, 1, 0) updated_kept
  from db_class c, t_saved s
 where (c.class_name = 't_analyze' or c.class_name in (select partition_class_name from db_partition where class_name = 't_analyze'))
   and s.kind = 'class' and s.name = c.class_name
 order by c.class_name;
select count (*)
  from db_class c, t_saved s
 where (c.class_name = 't_analyze' or c.class_name in (select partition_class_name from db_partition where class_name = 't_analyze'))
   and s.kind = 'class' and s.name = c.class_name;

evaluate 'Case 57: OWNER TO of a table keeps the created_time and updated_time of its grant to u_table_grantee';
alter table t_auth_owner owner to u_other;
select a.grantor.name grantor, if (a.created_time = s.created_time, 1, 0) created_kept, if (a.updated_time = s.updated_time, 1, 0) updated_kept
  from _db_auth a, t_saved s where a.grantee.name = 'U_TABLE_GRANTEE' and s.kind = 'auth' and s.name = a.grantee.name;

evaluate 'Case 58: OWNER TO of a procedure keeps the created_time and updated_time of its grant to u_proc_grantee';
alter procedure p_auth_owner owner to u_other;
select a.grantor.name grantor, if (a.created_time = s.created_time, 1, 0) created_kept, if (a.updated_time = s.updated_time, 1, 0) updated_kept
  from _db_auth a, t_saved s where a.grantee.name = 'U_PROC_GRANTEE' and s.kind = 'auth' and s.name = a.grantee.name;

evaluate 'Case 59: OWNER TO that merges the two grants to u_merge_grantee keeps the earlier created_time and the later updated_time';
alter table u_merge_owner.t_merge owner to u_merge_grantor;
select (select count (*) from t_saved where kind = 'auth' and name = 'U_MERGE_GRANTEE') grants_before,
       (select count (*) from _db_auth where grantee.name = 'U_MERGE_GRANTEE') grants_after,
       if (a.created_time = (select min (created_time) from t_saved where kind = 'auth' and name = 'U_MERGE_GRANTEE'), 1, 0) created_is_earlier,
       if (a.updated_time = (select max (updated_time) from t_saved where kind = 'auth' and name = 'U_MERGE_GRANTEE'), 1, 0) updated_is_later
  from _db_auth a where a.grantee.name = 'U_MERGE_GRANTEE';

evaluate 'Case 60: ADD MEMBERS changes the updated_time of the group and keeps that of the member';
alter user g_add add members u_add_member;
select x.name, if (x.updated_time > s.updated_time, 1, 0) updated_changed, if (x.updated_time = s.updated_time, 1, 0) updated_kept
  from _db_user x, t_saved s where x.name in ('G_ADD', 'U_ADD_MEMBER') and s.kind = 'user' and s.name = x.name
 order by x.name;

evaluate 'Case 61: DROP MEMBERS changes the updated_time of the group and keeps that of the member';
alter user g_drop drop members u_drop_member;
select x.name, if (x.updated_time > s.updated_time, 1, 0) updated_changed, if (x.updated_time = s.updated_time, 1, 0) updated_kept
  from _db_user x, t_saved s where x.name in ('G_DROP', 'U_DROP_MEMBER') and s.kind = 'user' and s.name = x.name
 order by x.name;

evaluate 'Case 62: CALL add_member changes the updated_time of the group and keeps that of the member';
--+ holdcas on;
call find_user ('G_CALL_ADD') on class db_user to group_call_add;
call add_member ('U_CALL_ADD') on group_call_add;
--+ holdcas off;
select x.name, if (x.updated_time > s.updated_time, 1, 0) updated_changed, if (x.updated_time = s.updated_time, 1, 0) updated_kept
  from _db_user x, t_saved s where x.name in ('G_CALL_ADD', 'U_CALL_ADD') and s.kind = 'user' and s.name = x.name
 order by x.name;

evaluate 'Case 63: CALL drop_member changes the updated_time of the group and keeps that of the member';
--+ holdcas on;
call find_user ('G_CALL_DROP') on class db_user to group_call_drop;
call drop_member ('U_CALL_DROP') on group_call_drop;
--+ holdcas off;
select x.name, if (x.updated_time > s.updated_time, 1, 0) updated_changed, if (x.updated_time = s.updated_time, 1, 0) updated_kept
  from _db_user x, t_saved s where x.name in ('G_CALL_DROP', 'U_CALL_DROP') and s.kind = 'user' and s.name = x.name
 order by x.name;

evaluate 'Case 64: CREATE USER GROUPS keeps the updated_time of the group';
create user u_groups groups g_groups;
select x.name, if (x.updated_time = s.updated_time, 1, 0) updated_kept
  from _db_user x, t_saved s where x.name = 'G_GROUPS' and s.kind = 'user' and s.name = x.name;

evaluate 'Case 65: ALTER USER COMMENT changes the updated_time of the user';
alter user u_comment comment 'c';
select x.name, if (x.updated_time > s.updated_time, 1, 0) updated_changed
  from _db_user x, t_saved s where x.name = 'U_COMMENT' and s.kind = 'user' and s.name = x.name;

evaluate 'Case 66: DROP USER of a group keeps the updated_time of its member';
drop user g_dropped;
select x.name, if (x.updated_time = s.updated_time, 1, 0) updated_kept
  from _db_user x, t_saved s where x.name = 'U_OF_DROPPED' and s.kind = 'user' and s.name = x.name;

evaluate 'Case 67: ALTER SERIAL with the same INCREMENT BY changes the updated_time of the serial';
alter serial s_same_inc increment by 1;
select x.name, if (x.updated_time > s.updated_time, 1, 0) updated_changed
  from _db_serial x, t_saved s where x.name = 's_same_inc' and s.kind = 'serial' and s.name = x.name;

evaluate 'Case 68: ALTER TRIGGER COMMENT changes the updated_time of the trigger';
alter trigger tr_comment comment 'c';
select x.name, if (x.updated_time > s.updated_time, 1, 0) updated_changed
  from _db_trigger x, t_saved s where x.name = 'tr_comment' and s.kind = 'trigger' and s.name = x.name;

evaluate 'Case 69: ALTER TRIGGER OWNER TO changes the updated_time of the trigger and keeps that of its action procedure';
alter trigger tr_owner owner to u_other;
select x.name, if (x.updated_time > s.updated_time, 1, 0) trigger_updated_changed, if (p.updated_time = sp.updated_time, 1, 0) action_updated_kept
  from _db_trigger x, t_saved s, _db_stored_procedure p, t_saved sp
 where x.name = 'tr_owner' and s.kind = 'trigger' and s.name = x.name
   and p.unique_name = x.action_block_sp and sp.kind = 'trsp' and sp.name = x.name;

evaluate 'Case 70: ALTER SERVER CHANGE host changes the updated_time of the server';
alter server sv_change change host = '127.0.0.1';
select x.link_name, if (x.updated_time > s.updated_time, 1, 0) updated_changed
  from _db_server x, t_saved s where x.link_name = 'sv_change' and s.kind = 'server' and s.name = x.link_name;

evaluate 'Case 71: CREATE OR REPLACE PROCEDURE keeps the created_time and changes the updated_time';
create or replace procedure p_replace () as language java name 'X.q()';
select x.sp_name, if (x.created_time = s.created_time, 1, 0) created_kept, if (x.updated_time > s.updated_time, 1, 0) updated_changed
  from _db_stored_procedure x, t_saved s where x.sp_name = 'p_replace' and s.kind = 'procedure' and s.name = x.sp_name;

evaluate 'Case 72: CREATE OR REPLACE SYNONYM keeps the created_time and changes the updated_time';
create or replace synonym s_replace for t_syn_b;
select x.name, if (x.created_time = s.created_time, 1, 0) created_kept, if (x.updated_time > s.updated_time, 1, 0) updated_changed
  from _db_synonym x, t_saved s where x.name = 's_replace' and s.kind = 'synonym' and s.name = x.name;

evaluate 'Case 73: CALL change_owner to the same owner by u_other outside DBA is refused as DBA-only and keeps the updated_time';
--+ holdcas on;
call login ('u_other', '') on class db_user;
call change_owner ('dba.t_cho_refused', 'dba') on class db_root;
call login ('dba', '') on class db_user;
--+ holdcas off;
select c.class_name, if (c.updated_time = s.updated_time, 1, 0) updated_kept
  from db_class c, t_saved s where c.class_name = 't_cho_refused' and s.kind = 'class' and s.name = c.class_name;

evaluate 'Case 74: CALL change_owner of a partition to the same owner is refused and keeps the updated_time of the partition';
call change_owner ('dba.t_cho_part__p__p0', 'dba') on class db_root;
select c.class_name, if (c.updated_time = s.updated_time, 1, 0) updated_kept
  from db_class c, t_saved s where c.class_name = 't_cho_part__p__p0' and s.kind = 'class' and s.name = c.class_name;

evaluate 'Case 75: ADD COLUMN with PROMOTE of a 230-character partition name on a table with no partitions is refused and leaves no column c and the updated_time';
alter table t_long_promote add column c int, promote partition qqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqq;
select c.class_name, if (c.updated_time = s.updated_time, 1, 0) updated_kept,
       (select count (*) from db_attribute where class_name = 't_long_promote' and attr_name = 'c') columns_c
  from db_class c, t_saved s where c.class_name = 't_long_promote' and s.kind = 'class' and s.name = c.class_name;

evaluate 'Case 76: ADD COLUMN with PROMOTE of a partition p.0 that does not exist is refused and leaves no column c and the updated_time';
alter table t_dot_promote add column c int, promote partition [p.0];
select c.class_name, if (c.updated_time = s.updated_time, 1, 0) updated_kept,
       (select count (*) from db_attribute where class_name = 't_dot_promote' and attr_name = 'c') columns_c
  from db_class c, t_saved s where c.class_name = 't_dot_promote' and s.kind = 'class' and s.name = c.class_name;

evaluate 'Case 77: an ADD COLUMN that fails in a procedure whose handler catches it keeps the updated_time of the table';
call p_sp_fail ();
select c.class_name, if (c.updated_time = s.updated_time, 1, 0) updated_kept
  from db_class c, t_saved s where c.class_name = 't_sp_fail' and s.kind = 'class' and s.name = c.class_name;

evaluate 'Case 78: a procedure that alters, drops and creates t_sp_loop twice in a loop succeeds and leaves the comment y2';
call p_sp_loop ();
select class_name, comment from db_class where class_name = 't_sp_loop';

evaluate 'Case 79: a deferred trigger that calls change_owner changes the owner and the updated_time of the table';
-- autocommit commits the INSERT, and the commit runs the deferred trigger
insert into t_deferred_fire values (1);
select c.class_name, c.owner_name, if (c.updated_time > s.updated_time, 1, 0) updated_changed
  from db_class c, t_saved s where c.class_name = 't_deferred' and s.kind = 'class' and s.name = c.class_name;

evaluate 'Case 80: an INSERT that reads a session variable and ROW_COUNT succeeds, and its trigger that calls change_owner changes the updated_time';
set @base_value = 1;
insert into t_rowcount values (@base_value + row_count ());
select count (*) from t_rowcount;
select c.class_name, if (c.updated_time > s.updated_time, 1, 0) updated_changed
  from db_class c, t_saved s where c.class_name = 't_rowcount_target' and s.kind = 'class' and s.name = c.class_name;

evaluate 'Case 81: one CALL of a procedure that alters two tables gives both the same new updated_time';
call p_sp_two ();
select if (a.updated_time > s.updated_time, 1, 0) updated_changed, if (a.updated_time = b.updated_time, 1, 0) same_updated
  from db_class a, db_class b, t_saved s
 where a.class_name = 't_sp_a' and b.class_name = 't_sp_b' and s.kind = 'class' and s.name = 't_sp_a';

autocommit off;

evaluate 'Case 82: a transaction that read t_tx_add sees its new updated_time after its ADD COLUMN';
select c.class_name, if (c.updated_time = s.updated_time, 1, 0) updated_kept
  from db_class c, t_saved s where c.class_name = 't_tx_add' and s.kind = 'class' and s.name = c.class_name;
alter table t_tx_add add column c int;
select c.class_name, if (c.updated_time > s.updated_time, 1, 0) updated_changed
  from db_class c, t_saved s where c.class_name = 't_tx_add' and s.kind = 'class' and s.name = c.class_name;
rollback;

evaluate 'Case 83: ROLLBACK of the ADD COLUMN keeps the updated_time of t_tx_add and leaves no column c';
select c.class_name, if (c.updated_time = s.updated_time, 1, 0) updated_kept,
       (select count (*) from db_attribute where class_name = 't_tx_add' and attr_name = 'c') columns_c
  from db_class c, t_saved s where c.class_name = 't_tx_add' and s.kind = 'class' and s.name = c.class_name;

evaluate 'Case 84: a transaction that read t_tx_owner sees its new updated_time after its change_owner to the same owner';
select c.class_name, if (c.updated_time = s.updated_time, 1, 0) updated_kept
  from db_class c, t_saved s where c.class_name = 't_tx_owner' and s.kind = 'class' and s.name = c.class_name;
call change_owner ('dba.t_tx_owner', 'dba') on class db_root;
select c.class_name, if (c.updated_time > s.updated_time, 1, 0) updated_changed
  from db_class c, t_saved s where c.class_name = 't_tx_owner' and s.kind = 'class' and s.name = c.class_name;
commit;

evaluate 'Case 85: COMMIT of the change_owner keeps the new updated_time of t_tx_owner';
select c.class_name, if (c.updated_time > s.updated_time, 1, 0) updated_changed
  from db_class c, t_saved s where c.class_name = 't_tx_owner' and s.kind = 'class' and s.name = c.class_name;

autocommit on;

evaluate 'Case 86: ALTER INDEX INVISIBLE changes the updated_time of the index and of the table';
alter index i_invisible on t_idx_invisible invisible;
select d.index_name, if (d.updated_time > s.updated_time, 1, 0) updated_changed
  from db_index d, t_saved s
 where d.class_name = 't_idx_invisible' and d.index_name = 'i_invisible' and s.kind = 'index' and s.name = 't_idx_invisible.i_invisible';
select c.class_name, if (c.updated_time > s.updated_time, 1, 0) updated_changed
  from db_class c, t_saved s where c.class_name = 't_idx_invisible' and s.kind = 'class' and s.name = c.class_name;

evaluate 'Case 87: ALTER INDEX VISIBLE changes the updated_time of the index and of the table';
alter index i_visible on t_idx_visible visible;
select d.index_name, if (d.updated_time > s.updated_time, 1, 0) updated_changed
  from db_index d, t_saved s
 where d.class_name = 't_idx_visible' and d.index_name = 'i_visible' and s.kind = 'index' and s.name = 't_idx_visible.i_visible';
select c.class_name, if (c.updated_time > s.updated_time, 1, 0) updated_changed
  from db_class c, t_saved s where c.class_name = 't_idx_visible' and s.kind = 'class' and s.name = c.class_name;

drop variable @base_value;
drop trigger tr_comment;
drop trigger u_other.tr_owner;
drop trigger tr_deferred;
drop trigger tr_rowcount;
drop procedure u_other.p_auth_owner;
drop procedure p_replace;
drop procedure p_sp_fail;
drop procedure p_sp_loop;
drop procedure p_sp_two;
drop synonym s_rebuild;
drop synonym s_drop;
drop synonym s_replace;
drop serial s_same_inc;
drop server sv_change;
drop view v_alter, v_replace;
drop table t_fk_child, t_fk_new, t_sub, t_sub2;
drop table t_plain1, t_plain2, t_plain3, t_plain4, t_plain5, t_hash, t_ai_pk1, t_ai_pk2, t_ai_pk3, t_ai_pk4, t_ai_pk5, t_ai_pk6, t_ai_pk7, t_ai_pk8, t_ai_pk9, t_ai_pk10, t_saved, t_add_idx, t_drop_idx, t_trunc, t_rebuild;
drop table t_modify_idx, t_change_idx, t_ridx_r, t_remove_part, t_coalesce, t_fidx_col;
drop table t_fk_parent, t_compact, t_modify, t_rename_col, t_change, t_default, t_col_comment;
drop table t_not_null, t_same_type, t_same_collate, t_same_owner, t_same_comment, t_ai_restart;
drop table t_idx_comment, t_renamed, t_syn_rebuild, t_syn_drop, t_view_base;
drop table t_promote, t_promote__p__p0, t_reorg, t_analyze_add, t_add_promote, t_add_promote__p__p0;
drop table t_promote_renamed, t_promote_rename__p__p0, t_long__p__pppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppp, nnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnn;
drop table u_other.t_change_owner, t_cho_same, t_pair_a2, t_pair_b2, t_add_part;
drop table t_super, t_super2, u_other.t_ai_owner, t_ai_rename_col, t_ai_renamed, t_ai_modify;
drop table t_grant, t_revoke, t_stats, t_fk_target, t_fk_target2, t_add_part_keep, t_analyze;
drop table u_other.t_auth_owner, u_merge_grantor.t_merge, t_trg_comment, t_trg_owner, t_syn_a, t_syn_b;
drop table t_cho_refused, t_cho_part, t_long_promote, t_dot_promote, t_sp_fail, t_sp_loop;
drop table u_other.t_deferred, t_deferred_fire, t_rowcount, t_rowcount_target, t_sp_a, t_sp_b;
drop table t_tx_add, t_tx_owner, t_idx_invisible, t_idx_visible;
drop user u_groups;
drop user g_groups;
drop user u_of_dropped;
drop user u_comment;
drop user g_add;
drop user u_add_member;
drop user g_drop;
drop user u_drop_member;
drop user g_call_add;
drop user u_call_add;
drop user g_call_drop;
drop user u_call_drop;
drop user u_merge_grantee;
drop user u_merge_grantor;
drop user u_merge_owner;
drop user u_proc_grantee;
drop user u_table_grantee;
drop user u_other;
