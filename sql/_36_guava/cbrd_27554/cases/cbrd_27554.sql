/**
 *  This test case verifies CBRD-27554: unify the privileges that show the rows
 *  of information_schema views with the db_* views
 *
 *  A user sees a table, view, column, partition, index, constraint or
 *  trigger of another owner only with the SELECT privilege, held directly,
 *  through a group or through PUBLIC; other privileges show nothing. Every
 *  user sees every sequence, schemata shows only the schemas of the user and
 *  its groups, and a foreign server shows only to its owner. The owner of a
 *  table also sees the privileges that others granted on it, while u_ins,
 *  which granted nothing and belongs only to PUBLIC, sees only the
 *  privileges granted to it or to PUBLIC.
 *
 *  Coverage:
 *    Case 1:  u_ins with INSERT, UPDATE, DELETE and ALTER sees only t_pub,
 *             granted to PUBLIC, and the sequence s_vis of u_own
 *    Case 2:  u_sel with SELECT sees every table, view, partition, index,
 *             constraint and trigger of u_own, but not its foreign server
 *    Case 3:  u_grp sees t_vis through its group g_sel and t_pub through PUBLIC
 *    Case 4:  schemata shows u_ins only its own schema and PUBLIC, and u_grp
 *             also the schema of its group g_sel
 *    Case 5:  the owner u_own sees the foreign server and the table privilege
 *             that u_sel granted to u_regrantee
 *    Case 6:  u_ins sees only the privileges granted to it or to PUBLIC
 */

create user g_sel;
create user u_own;
create user u_ins;
create user u_sel;
create user u_grp groups g_sel;
create user u_regrantee;

-- for Cases 1 to 3 and 5: a server takes a new owner only from the DBA
drop server if exists srv_vis;
drop server if exists u_own.srv_vis;
create server srv_vis (host='localhost', port=33000, dbname=basic, user=dba);
alter server srv_vis owner to u_own;

--+ holdcas on;
call login('u_own', '') on class db_user;

drop view if exists v_vis;
drop table if exists t_child, t_vis, t_part, t_pub;
drop serial if exists s_vis;
create table t_vis (id int, v int, constraint pk_vis primary key (id));
create index i_vis_v on t_vis (v);
create table t_child (pid int, constraint fk_child foreign key (pid) references t_vis (id));
create view v_vis as select id from t_vis;
create table t_part (a int) partition by list (a) (partition p_one values in (1), partition p_two values in (2));
create trigger tr_vis before insert on t_vis execute print 'tr_vis';
create serial s_vis;
create table t_pub (a int);

grant insert, update, delete, alter on t_vis to u_ins;
grant insert, update, delete, alter on t_child to u_ins;
grant insert, update, delete, alter on v_vis to u_ins;
grant insert, update, delete, alter on t_part to u_ins;
grant select on t_vis to u_sel;
grant select on t_child to u_sel with grant option;
grant select on v_vis to u_sel;
grant select on t_part to u_sel;
grant select on t_vis to g_sel;
grant select on t_pub to public;

call login('u_sel', '') on class db_user;
grant select on u_own.t_child to u_regrantee;

-- Cases 1 to 3 run the same query as different users: each row is one
-- object of u_own and the information_schema view that shows it
call login('u_ins', '') on class db_user;
evaluate 'Case 1: u_ins with INSERT, UPDATE, DELETE and ALTER sees only t_pub, granted to PUBLIC, and the sequence s_vis of u_own';
select 'tables', table_name from information_schema.tables where table_schema = 'U_OWN' union all select 'views', table_name from information_schema.views where table_schema = 'U_OWN' union all select 'columns', table_name || '.' || column_name from information_schema.columns where table_schema = 'U_OWN' union all select 'partitions', partition_name from information_schema.partitions where table_schema = 'U_OWN' union all select 'statistics', index_name || '.' || column_name from information_schema.statistics where table_schema = 'U_OWN' union all select 'key_column_usage', constraint_name from information_schema.key_column_usage where table_schema = 'U_OWN' union all select 'table_constraints', constraint_name from information_schema.table_constraints where table_schema = 'U_OWN' union all select 'referential_constraints', constraint_name from information_schema.referential_constraints where constraint_schema = 'U_OWN' union all select 'triggers', trigger_name from information_schema.triggers where trigger_schema = 'U_OWN' union all select 'sequences', sequence_name from information_schema.sequences where sequence_schema = 'U_OWN' union all select 'foreign_servers', foreign_server_name from information_schema.foreign_servers where foreign_server_name = 'srv_vis' order by 1, 2;

call login('u_sel', '') on class db_user;
evaluate 'Case 2: u_sel with SELECT sees every table, view, partition, index, constraint and trigger of u_own, but not its foreign server';
select 'tables', table_name from information_schema.tables where table_schema = 'U_OWN' union all select 'views', table_name from information_schema.views where table_schema = 'U_OWN' union all select 'columns', table_name || '.' || column_name from information_schema.columns where table_schema = 'U_OWN' union all select 'partitions', partition_name from information_schema.partitions where table_schema = 'U_OWN' union all select 'statistics', index_name || '.' || column_name from information_schema.statistics where table_schema = 'U_OWN' union all select 'key_column_usage', constraint_name from information_schema.key_column_usage where table_schema = 'U_OWN' union all select 'table_constraints', constraint_name from information_schema.table_constraints where table_schema = 'U_OWN' union all select 'referential_constraints', constraint_name from information_schema.referential_constraints where constraint_schema = 'U_OWN' union all select 'triggers', trigger_name from information_schema.triggers where trigger_schema = 'U_OWN' union all select 'sequences', sequence_name from information_schema.sequences where sequence_schema = 'U_OWN' union all select 'foreign_servers', foreign_server_name from information_schema.foreign_servers where foreign_server_name = 'srv_vis' order by 1, 2;

call login('u_grp', '') on class db_user;
evaluate 'Case 3: u_grp sees t_vis through its group g_sel and t_pub through PUBLIC';
select 'tables', table_name from information_schema.tables where table_schema = 'U_OWN' union all select 'views', table_name from information_schema.views where table_schema = 'U_OWN' union all select 'columns', table_name || '.' || column_name from information_schema.columns where table_schema = 'U_OWN' union all select 'partitions', partition_name from information_schema.partitions where table_schema = 'U_OWN' union all select 'statistics', index_name || '.' || column_name from information_schema.statistics where table_schema = 'U_OWN' union all select 'key_column_usage', constraint_name from information_schema.key_column_usage where table_schema = 'U_OWN' union all select 'table_constraints', constraint_name from information_schema.table_constraints where table_schema = 'U_OWN' union all select 'referential_constraints', constraint_name from information_schema.referential_constraints where constraint_schema = 'U_OWN' union all select 'triggers', trigger_name from information_schema.triggers where trigger_schema = 'U_OWN' union all select 'sequences', sequence_name from information_schema.sequences where sequence_schema = 'U_OWN' union all select 'foreign_servers', foreign_server_name from information_schema.foreign_servers where foreign_server_name = 'srv_vis' order by 1, 2;

call login('u_ins', '') on class db_user;
evaluate 'Case 4: schemata shows u_ins only its own schema and PUBLIC, and u_grp also the schema of its group g_sel';
select schema_name from information_schema.schemata order by schema_name;
call login('u_grp', '') on class db_user;
select schema_name from information_schema.schemata order by schema_name;

call login('u_own', '') on class db_user;
evaluate 'Case 5: the owner u_own sees the foreign server and the table privilege that u_sel granted to u_regrantee';
select foreign_server_name from information_schema.foreign_servers where foreign_server_name = 'srv_vis';
select grantor, grantee, table_name, privilege_type from information_schema.table_privileges where table_schema = 'U_OWN' order by grantor, grantee, table_name, privilege_type;

call login('u_ins', '') on class db_user;
evaluate 'Case 6: u_ins sees only the privileges granted to it or to PUBLIC';
select grantor, grantee, table_name, privilege_type from information_schema.table_privileges where table_schema = 'U_OWN' order by grantor, grantee, table_name, privilege_type;

call login('dba', '') on class db_user;
--+ holdcas off;

drop server u_own.srv_vis;
drop trigger u_own.tr_vis;
drop serial u_own.s_vis;
drop view u_own.v_vis;
drop table u_own.t_child, u_own.t_vis, u_own.t_part, u_own.t_pub;
drop user u_regrantee;
drop user u_grp;
drop user u_sel;
drop user u_ins;
drop user u_own;
drop user g_sel;
