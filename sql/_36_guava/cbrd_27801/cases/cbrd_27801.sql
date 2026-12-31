/**
 *  This test case verifies CBRD-27801: an UPDATE of a row with values stored out of row in a table whose primary key has more than one column
 *
 *  A record larger than the inline target of 4060 bytes on a 16 KB page moves its large
 *  variable-length values out of row (OOS). When an UPDATE leaves such a record, the master logs
 *  one replication item for each OOS value, each with the primary key of the row. Before the fix
 *  the key of these items was logged empty when the primary key had more than one column, and an
 *  HA slave stopped applying replication at the first such UPDATE. Every UPDATE path that leaves
 *  OOS values in a row of such a table is run here: a plain UPDATE of a column in or out of row,
 *  an UPDATE of a key column that is itself out of row, an UPDATE of many rows, an UPDATE in a
 *  partitioned table, MERGE, and a referential action. Each case prints the rows it leaves with
 *  the length and the MD5 of each large value, so the HA replication run of this file compares
 *  them with the slave. The case that loads a table also prints the HAS_OOS flag of the record
 *  header, which the SELECT_RECORD_INFO hint returns as the value 8 in t_flags.
 *
 *  Coverage:
 *    Case 1: with the key (id, k) and a 5000-byte BIT VARYING payload, the payload of each row goes out of row
 *    Case 2: an UPDATE of a column that is not out of row keeps the payload
 *    Case 3: an UPDATE of the payload writes the new 5000-byte value
 *    Case 4: one UPDATE of three rows writes new payloads, and an UPDATE of the key column k moves one row to a new key
 *    Case 5: MERGE updates the matched row
 *    Case 6: with the key (tenant, k) whose k is a 5107-byte BIT VARYING value, the key of each row goes out of row
 *    Case 7: an UPDATE of the key column k moves the row to the new key
 *    Case 8: in a table partitioned by range on p with the key (id, p), the payload of each row goes out of row
 *    Case 9: an UPDATE inside a partition and an UPDATE that moves a row to the other partition keep the payloads
 *    Case 10: with a child of the key (id, k) and a payload out of row, the payload goes out of row
 *    Case 11: ON UPDATE SET NULL sets the reference of the child row and keeps its payload
 */

-- clear the tables that an earlier run may have left, each child table before its parent
drop table if exists t_cpk;
drop table if exists t_cpk_key;
drop table if exists t_cpk_part;
drop table if exists t_cpk_child;
drop table if exists t_cpk_parent;

evaluate 'Case 1: with the key (id, k) and a 5000-byte BIT VARYING payload, the payload of each row goes out of row';
-- each payload is 5000 bytes of BIT VARYING, written as hex text, above the inline target of 4060 bytes, so it moves out of row; the key columns stay in the record
create table t_cpk (id int, k int, tag varchar(8), v bit varying, constraint pk_cpk primary key (id, k));
insert into t_cpk values (1, 1, 'a', cast(repeat('ab', 5000) as bit varying)), (2, 1, 'a', cast(repeat('ab', 5000) as bit varying)), (3, 1, 'a', cast(repeat('ab', 5000) as bit varying));
select id, k, tag, octet_length(v), md5(v) from t_cpk order by id, k;
-- the SELECT_RECORD_INFO hint reads every slot of the heap, so it runs only on a table that no UPDATE and no DELETE has touched since its CREATE
-- the filter t_insid is not null and t_delid is null keeps only live records
select /*+ SELECT_RECORD_INFO */ id, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_cpk where t_insid is not null and t_delid is null order by id;

evaluate 'Case 2: an UPDATE of a column that is not out of row keeps the payload';
-- the issue reproduction: the UPDATE assigns no OOS column, and the row it leaves still has its payload out of row
update t_cpk set tag = 'b' where id = 1;
select id, k, tag, octet_length(v), md5(v) from t_cpk order by id, k;

evaluate 'Case 3: an UPDATE of the payload writes the new 5000-byte value';
update t_cpk set v = cast(repeat('cd', 5000) as bit varying) where id = 2;
select id, k, tag, octet_length(v), md5(v) from t_cpk order by id, k;

evaluate 'Case 4: one UPDATE of three rows writes new payloads, and an UPDATE of the key column k moves one row to a new key';
update t_cpk set tag = 'c', v = cast(repeat('ef', 5000) as bit varying) where id <= 3;
select id, k, tag, octet_length(v), md5(v) from t_cpk order by id, k;
update t_cpk set k = 9 where id = 3;
select id, k, tag, octet_length(v), md5(v) from t_cpk order by id, k;

evaluate 'Case 5: MERGE updates the matched row';
merge into t_cpk t using (select 1 as id, 1 as k from db_root) s on (t.id = s.id and t.k = s.k) when matched then update set t.tag = 'd';
select id, k, tag, octet_length(v), md5(v) from t_cpk order by id, k;

evaluate 'Case 6: with the key (tenant, k) whose k is a 5107-byte BIT VARYING value, the key of each row goes out of row';
-- each key is 1701 + 1703 + 1703 = 5107 bytes of BIT VARYING, so the key column k itself moves out of row; the keys of rows 1 and 2 differ only in the last byte
create table t_cpk_key (id int, note int, tenant int, k bit varying, constraint pk_cpk_key primary key (tenant, k));
insert into t_cpk_key values (1, 101, 7, cast(concat(repeat('a1', 1701), repeat('b2', 1703), repeat('c3', 1703)) as bit varying)), (2, 202, 7, cast(concat(repeat('a1', 1701), repeat('b2', 1703), repeat('c3', 1702), 'c4') as bit varying));
select id, note, tenant, octet_length(k), md5(k) from t_cpk_key order by id;
select /*+ SELECT_RECORD_INFO */ id, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_cpk_key where t_insid is not null and t_delid is null order by id;

evaluate 'Case 7: an UPDATE of the key column k moves the row to the new key';
update t_cpk_key set k = cast(concat(repeat('d4', 1701), repeat('e5', 1703), repeat('f6', 1703)) as bit varying) where id = 1;
select id, note, tenant, octet_length(k), md5(k) from t_cpk_key order by id;

evaluate 'Case 8: in a table partitioned by range on p with the key (id, p), the payload of each row goes out of row';
-- a partitioned table must have the partition key in its primary key, so the key has two columns
create table t_cpk_part (id int, p int, tag varchar(8), v bit varying, constraint pk_cpk_part primary key (id, p)) partition by range (p) (partition p0 values less than (10), partition p1 values less than maxvalue);
insert into t_cpk_part values (1, 1, 'a', cast(repeat('ab', 5000) as bit varying)), (2, 2, 'a', cast(repeat('ab', 5000) as bit varying));
select id, p, tag, octet_length(v), md5(v) from t_cpk_part order by id, p;
select /*+ SELECT_RECORD_INFO */ id, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_cpk_part__p__p0 where t_insid is not null and t_delid is null order by id;

evaluate 'Case 9: an UPDATE inside a partition and an UPDATE that moves a row to the other partition keep the payloads';
update t_cpk_part set tag = 'b' where id = 1;
-- p = 20 belongs to partition p1, so row 2 moves out of partition p0
update t_cpk_part set p = 20, tag = 'c' where id = 2;
select id, p, tag, octet_length(v), md5(v) from t_cpk_part order by id, p;
select id, p from t_cpk_part__p__p0 order by id, p;
select id, p from t_cpk_part__p__p1 order by id, p;

evaluate 'Case 10: with a child of the key (id, k) and a payload out of row, the payload goes out of row';
create table t_cpk_parent (p int, constraint pk_cpk_parent primary key (p));
create table t_cpk_child (id int, k int, pid int, v bit varying, constraint pk_cpk_child primary key (id, k), constraint fk_cpk_child_parent foreign key (pid) references t_cpk_parent (p) on update set null);
insert into t_cpk_parent values (1);
insert into t_cpk_child values (1, 1, 1, cast(repeat('ab', 5000) as bit varying));
select id, k, pid, octet_length(v), md5(v) from t_cpk_child order by id, k;
select /*+ SELECT_RECORD_INFO */ id, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_cpk_child where t_insid is not null and t_delid is null order by id;

evaluate 'Case 11: ON UPDATE SET NULL sets the reference of the child row and keeps its payload';
-- the referential action, not a statement on the child, updates the child row
update t_cpk_parent set p = 2 where p = 1;
select p from t_cpk_parent order by p;
select id, k, pid, octet_length(v), md5(v) from t_cpk_child order by id, k;

drop table t_cpk;
drop table t_cpk_key;
drop table t_cpk_part;
drop table t_cpk_child;
drop table t_cpk_parent;
