/**
 *  This test case verifies CBRD-28254: a composite index key of a row written before DROP COLUMN gets a buffer large enough for its value out of row
 *
 *  A record larger than the inline target of 4060 bytes on a 16 KB page moves its large
 *  variable-length values out of row (OOS) and keeps a 24-byte stub of each in the row.
 *  To size the buffer of a composite index key, the engine adds the length of each OOS value
 *  of the key to the record length. Before the fix it found that value at the position that the
 *  column has in the latest representation, while the key itself was read from the representation
 *  that the row was written with. The DROP of a variable-length column declared after the key
 *  column moves the key column to another position, so for a row written before the DROP the
 *  buffer was sized from another field, and the whole OOS value was written past its end.
 *  A DELETE or an UPDATE of such a row then stopped the server or overwrote its stack.
 *  Now the size is read from the representation of the row.
 *
 *  Each case drops such a column, changes a row written before the DROP, and prints the rows
 *  by a heap scan and the row of each key by a lookup through the index. The rows of each table
 *  have different keys, and the cases print the length and the MD5 of each value out of row.
 *
 *  Coverage:
 *    Case 1:  composite index, DELETE of a row written before the DROP removes it from the heap and from the index
 *    Case 2:  composite index, UPDATE of the other key column of a row written before the DROP moves its index entry
 *    Case 3:  unique composite index, DELETE of a row written before the DROP, and an INSERT of the same key succeeds again
 *    Case 4:  values of 15000 and 5000 bytes out of row, the key holds the larger one, DELETE of a row written before the DROP
 */

drop table if exists t_key_del, t_key_upd, t_key_uniq, t_key_two;

-- a cast to BIT VARYING reads two hex digits per byte, and a BIT VARYING value is not compressed:
-- each value of c in Cases 1 to 3 is 5000 bytes, more than 900 bytes above the inline target of 4060 bytes, so it moves out of row
-- v is declared after c, so its DROP changes the position of c in the variable offset table of the latest representation,
-- and a row written before the DROP keeps c at its old position
-- the SELECT_RECORD_INFO hint returns the HAS_OOS flag of the record header as the value 8 in t_flags,
-- and it reads every slot of the heap, so each case runs it before its first DELETE or UPDATE

evaluate 'Case 1: composite index, DELETE of a row written before the DROP removes it from the heap and from the index';
create table t_key_del (id int, c bit varying, v varchar(100));
create index i_key_del on t_key_del (c, id);
insert into t_key_del values (1, cast(repeat('a1', 5000) as bit varying), 'v1'), (2, cast(repeat('b2', 5000) as bit varying), 'v2');
select /*+ SELECT_RECORD_INFO */ id, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_key_del where id is not null order by id;
alter table t_key_del drop column v;
-- row 3 is written after the DROP, in the latest representation
insert into t_key_del values (3, cast(repeat('c3', 5000) as bit varying));
delete from t_key_del where id = 1;
select id, octet_length(c), md5(c) from t_key_del where id > 0 using index none order by id;
--@queryplan
select id, md5(c) from t_key_del where c = cast(repeat('a1', 5000) as bit varying) using index i_key_del(+) order by id;
--@queryplan
select id, md5(c) from t_key_del where c = cast(repeat('b2', 5000) as bit varying) using index i_key_del(+) order by id;
--@queryplan
select id, md5(c) from t_key_del where c = cast(repeat('c3', 5000) as bit varying) using index i_key_del(+) order by id;

evaluate 'Case 2: composite index, UPDATE of the other key column of a row written before the DROP moves its index entry';
create table t_key_upd (id int, c bit varying, v varchar(100));
create index i_key_upd on t_key_upd (c, id);
insert into t_key_upd values (1, cast(repeat('a1', 5000) as bit varying), 'v1'), (2, cast(repeat('b2', 5000) as bit varying), 'v2');
select /*+ SELECT_RECORD_INFO */ id, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_key_upd where id is not null order by id;
alter table t_key_upd drop column v;
update t_key_upd set id = 11 where id = 1;
select id, octet_length(c), md5(c) from t_key_upd where id > 0 using index none order by id;
--@queryplan
select id, md5(c) from t_key_upd where c = cast(repeat('a1', 5000) as bit varying) using index i_key_upd(+) order by id;
--@queryplan
select id, md5(c) from t_key_upd where c = cast(repeat('b2', 5000) as bit varying) using index i_key_upd(+) order by id;

evaluate 'Case 3: unique composite index, DELETE of a row written before the DROP, and an INSERT of the same key succeeds again';
create table t_key_uniq (id int, c bit varying, v varchar(100));
create unique index u_key_uniq on t_key_uniq (c, id);
insert into t_key_uniq values (1, cast(repeat('a1', 5000) as bit varying), 'v1'), (2, cast(repeat('b2', 5000) as bit varying), 'v2');
select /*+ SELECT_RECORD_INFO */ id, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_key_uniq where id is not null order by id;
alter table t_key_uniq drop column v;
delete from t_key_uniq where id = 1;
--@queryplan
select id, md5(c) from t_key_uniq where c = cast(repeat('a1', 5000) as bit varying) using index u_key_uniq(+) order by id;
-- the next INSERT writes the key of row 1 into the unique index again, where the DELETE above removed it
insert into t_key_uniq values (1, cast(repeat('a1', 5000) as bit varying));
select id, octet_length(c), md5(c) from t_key_uniq where id > 0 using index none order by id;
--@queryplan
select id, md5(c) from t_key_uniq where c = cast(repeat('a1', 5000) as bit varying) using index u_key_uniq(+) order by id;
--@queryplan
select id, md5(c) from t_key_uniq where c = cast(repeat('b2', 5000) as bit varying) using index u_key_uniq(+) order by id;

evaluate 'Case 4: values of 15000 and 5000 bytes out of row, the key holds the larger one, DELETE of a row written before the DROP';
-- a record with c of 15000 bytes and b of 5000 bytes moves c, the larger value, out of row first and is still above
-- the inline target of 4060 bytes, so b moves out of row too
-- the DROP of v, declared after c and b, moves c to the position that b holds in a row written before the DROP,
-- so before the fix the buffer was sized from the 5000 bytes of b, above the 4 KB stack buffer, and the key of 15000 bytes was written past its end
create table t_key_two (id int, c bit varying, b bit varying, v varchar(100));
create index i_key_two on t_key_two (c, id);
insert into t_key_two values (1, cast(repeat('d4', 15000) as bit varying), cast(repeat('e5', 5000) as bit varying), 'v1'), (2, cast(repeat('f6', 15000) as bit varying), cast(repeat('a7', 5000) as bit varying), 'v2');
select /*+ SELECT_RECORD_INFO */ id, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_key_two where id is not null order by id;
alter table t_key_two drop column v;
delete from t_key_two where id = 1;
select id, octet_length(c), md5(c), octet_length(b), md5(b) from t_key_two where id > 0 using index none order by id;
--@queryplan
select id, md5(c) from t_key_two where c = cast(repeat('d4', 15000) as bit varying) using index i_key_two(+) order by id;
--@queryplan
select id, md5(c) from t_key_two where c = cast(repeat('f6', 15000) as bit varying) using index i_key_two(+) order by id;

drop table t_key_del, t_key_upd, t_key_uniq, t_key_two;
