/**
 *  This test case verifies CBRD-28922: Do not unpack the key type of a B-tree root header on every index operation
 *
 *  The server used to unpack the key type that the root header of an index holds for each insert, delete and unique
 *  lookup, and UPDATE built the type of a multi-column key again for each row and index. With the change the server
 *  keeps the type of each distinct key type in one table, and the type that UPDATE uses in the class representation.
 *  No result changes, so a build without the change prints the same answer. The cases guard against a key type that is
 *  kept too long or mixed up with a similar one, and a debug build also compares, in each lookup, the kept type with
 *  the one that it unpacks.
 *
 *  Each query that names an index is followed by its twin with USING INDEX NONE, whose rows must be the same. Queries
 *  in a row that differ only in the index share one twin.
 *
 *  Coverage:
 *    Case 1:  composite keys whose types differ in one thing only - a length, a scale or the directions
 *    Case 2:  single column keys of BIT, CHAR, NUMERIC, ENUM of 64 values and a case-insensitive VARCHAR
 *    Case 3:  object keys in both directions and in a composite key
 *    Case 4:  UPDATE through mixed directions, NULL, a function index, a filtered index and a prefix index
 *    Case 5:  an index dropped and created again under its name with other columns and directions
 *    Case 6:  a table dropped and created again under its name with other key types
 *    Case 7:  ALTER of an indexed column, with an UPDATE before the commit and after it, at READ COMMITTED
 *    Case 8:  ALTER of an indexed column, with an UPDATE before the commit and after it, at REPEATABLE READ
 *    Case 9:  ALTER and new index directions rolled back, then UPDATE, at READ COMMITTED
 *    Case 10: Case 9 at REPEATABLE READ
 *    Case 11: Case 9 at SERIALIZABLE
 *    Case 12: a refused ALTER, then UPDATE
 *    Case 13: foreign keys to a primary key with a DESC column, with two DELETEs of the parent
 *    Case 14: foreign keys to a partitioned parent
 *    Case 15: rows that move between partitions, read through a local index
 *    Case 16: MERGE, REPLACE and ON DUPLICATE KEY UPDATE that change the key columns
 *    Case 17: a correlated subquery that opens the same index scan for each outer row
 *    Case 18: key info and node info of indexes with more than one leaf page, and a covering scan
 *    Case 19: a date bound to a session variable, then writes through a VARCHAR key
 *    Case 20: keys that are equal in the collation before a DDL and differ in the one after it
 */

drop table if exists t28922_near_a, t28922_near_b, t28922_near_c, t28922_near_d, t28922_long, t28922_date, t28922_coll, t28922_one, t28922_obj, t28922_ref, t28922_mix;
drop table if exists t28922_again, t28922_name, t28922_alt, t28922_back, t28922_ref_c, t28922_ref_n, t28922_par;
drop table if exists t28922_ref_p, t28922_hpar, t28922_rng, t28922_dml, t28922_src, t28922_in, t28922_out, t28922_seq;

-- 3,000 rows, the source of the larger tables
create table t28922_seq (i int primary key);
insert into t28922_seq select rownum from db_class a, db_class b, db_class c limit 3000;


evaluate 'Case 1: composite keys whose types differ in one thing only - a length, a scale or the directions; result = the rows of the twin';
-- near_b has a longer v, near_c another scale of n, and near_d other directions than near_a
create table t28922_near_a (id int, a int, v varchar(10), n numeric(10,2));
create table t28922_near_b (id int, a int, v varchar(20), n numeric(10,2));
create table t28922_near_c (id int, a int, v varchar(10), n numeric(10,3));
create table t28922_near_d (id int, a int, v varchar(10), n numeric(10,2));
create unique index u_near on t28922_near_a (a, v, n);
create unique index u_near on t28922_near_b (a, v, n);
create unique index u_near on t28922_near_c (a, v, n);
create unique index u_near on t28922_near_d (a desc, v, n desc);
insert into t28922_near_a select i, mod(i, 3), 'v' || i, i + 0.25 from t28922_seq where i <= 6;
insert into t28922_near_b select i, mod(i, 3), 'v' || i, i + 0.25 from t28922_seq where i <= 6;
insert into t28922_near_c select i, mod(i, 3), 'v' || i, i + 0.25 from t28922_seq where i <= 6;
insert into t28922_near_d select i, mod(i, 3), 'v' || i, i + 0.25 from t28922_seq where i <= 6;
insert into t28922_near_a values (8, -2147483648, '0123456789', 99999999.99);
insert into t28922_near_b values (8, -2147483648, '01234567890123456789', 99999999.99);
insert into t28922_near_c values (8, -2147483648, '0123456789', 9999999.999);
insert into t28922_near_d values (8, 2147483647, '', -99999999.99);
-- must fail: repeats the key of row 1
insert into t28922_near_a values (9, 1, 'v1', 1.25);
-- must fail: repeats the key of row 1
insert into t28922_near_b values (9, 1, 'v1', 1.25);
-- must fail: repeats the key of row 1
insert into t28922_near_c values (9, 1, 'v1', 1.25);
-- must fail: repeats the key of row 1
insert into t28922_near_d values (9, 1, 'v1', 1.25);
-- must fail: NUMERIC(10,2) rounds n to the one of row 1
insert into t28922_near_a values (9, 1, 'v1', 1.251);
-- NUMERIC(10,3) keeps n, so the key is new
insert into t28922_near_c values (9, 1, 'v1', 1.251);
update t28922_near_a set v = v || 'x', n = n + 1 where id in (2, 4);
update t28922_near_b set v = v || 'x', n = n + 1 where id in (2, 4);
update t28922_near_c set v = v || 'x', n = n + 1 where id in (2, 4);
update t28922_near_d set v = v || 'x', n = n + 1 where id in (2, 4);
delete from t28922_near_a where id = 3;
delete from t28922_near_b where id = 3;
delete from t28922_near_c where id = 3;
delete from t28922_near_d where id = 3;
--@queryplan
select id, a, v, n from t28922_near_a where a >= -2147483648 and v >= '' using index u_near order by id;
select id, a, v, n from t28922_near_a where a >= -2147483648 and v >= '' using index none order by id;
--@queryplan
select id, a, v, n from t28922_near_b where a >= -2147483648 and v >= '' using index u_near order by id;
select id, a, v, n from t28922_near_b where a >= -2147483648 and v >= '' using index none order by id;
--@queryplan
select id, a, v, n from t28922_near_c where a >= -2147483648 and v >= '' using index u_near order by id;
select id, a, v, n from t28922_near_c where a >= -2147483648 and v >= '' using index none order by id;
--@queryplan
select id, a, v, n from t28922_near_d where a >= -2147483648 and v >= '' using index u_near order by id;
select id, a, v, n from t28922_near_d where a >= -2147483648 and v >= '' using index none order by id;


evaluate 'Case 2: single column keys of BIT, CHAR, NUMERIC, ENUM of 64 values and a case-insensitive VARCHAR; result = the rows of the twin';
create table t28922_one (id int, f bit(12), c char(6), n numeric(38,10), w varchar(20) collate utf8_en_ci,
  e enum ('item_01', 'item_02', 'item_03', 'item_04', 'item_05', 'item_06', 'item_07', 'item_08', 'item_09', 'item_10', 'item_11', 'item_12', 'item_13', 'item_14', 'item_15', 'item_16', 'item_17', 'item_18', 'item_19', 'item_20', 'item_21', 'item_22', 'item_23', 'item_24', 'item_25', 'item_26', 'item_27', 'item_28', 'item_29', 'item_30', 'item_31', 'item_32', 'item_33', 'item_34', 'item_35', 'item_36', 'item_37', 'item_38', 'item_39', 'item_40', 'item_41', 'item_42', 'item_43', 'item_44', 'item_45', 'item_46', 'item_47', 'item_48', 'item_49', 'item_50', 'item_51', 'item_52', 'item_53', 'item_54', 'item_55', 'item_56', 'item_57', 'item_58', 'item_59', 'item_60', 'item_61', 'item_62', 'item_63', 'item_64'));
create unique index u_bit on t28922_one (f desc);
create unique index u_char on t28922_one (c);
create unique index u_num on t28922_one (n desc);
create unique index u_word on t28922_one (w);
create index i_enum on t28922_one (e desc);
insert into t28922_one values (1, X'001', 'a', 0.0000000001, 'One', 1), (2, X'fff', '', -9999999999999999999999999999.9999999999, '', 64);
insert into t28922_one values (3, X'0f0', 'abcdef', 9999999999999999999999999999.9999999999, 'three', 33);
-- must fail: f repeats the one of row 2
insert into t28922_one values (5, X'fff', 'new', 5, 'new', 5);
-- must fail: c repeats the one of row 1
insert into t28922_one values (5, X'005', 'a', 5, 'new', 5);
-- must fail: n repeats the one of row 1
insert into t28922_one values (5, X'005', 'new', 0.0000000001, 'new', 5);
-- must fail: utf8_en_ci takes ONE for the w of row 1
insert into t28922_one values (5, X'005', 'new', 5, 'ONE', 5);
-- repeats no key
insert into t28922_one values (5, X'005', 'new', 5, 'new', 5);
update t28922_one set f = X'ff0', c = 'zz', n = -n, w = 'Uno', e = 'item_40' where id = 1;
delete from t28922_one where id = 3;
--@queryplan
select id, f from t28922_one where f >= X'000' using index u_bit order by id;
select id, f from t28922_one where f >= X'000' using index none order by id;
--@queryplan
select id, '[' || c || ']' from t28922_one where c >= '' using index u_char order by id;
select id, '[' || c || ']' from t28922_one where c >= '' using index none order by id;
-- as a string: a JDBC client can print a NUMERIC this small with an exponent
--@queryplan
select id, cast(n as varchar(50)) from t28922_one where n <= 5 using index u_num order by id;
select id, cast(n as varchar(50)) from t28922_one where n <= 5 using index none order by id;
-- the optimizer reads no index of a utf8_en_ci column, so the key info hint reads the keys of u_word. No count of
-- the keys: the hint also returns the old keys of the UPDATE and the DELETE until vacuum removes them
select /*+ SELECT_KEY_INFO(u_word) */ min(key_key), max(key_key) from t28922_one;
select min(w), max(w) from t28922_one;
--@queryplan
select id, e from t28922_one where e in ('item_05', 'item_40', 'item_64') using index i_enum order by id;
select id, e from t28922_one where e in ('item_05', 'item_40', 'item_64') using index none order by id;


evaluate 'Case 3: object keys in both directions and in a composite key; result = the rows of the twin';
create table t28922_ref (id int) dont_reuse_oid;
create table t28922_obj (i int, o t28922_ref);
insert into t28922_ref select i from t28922_seq where i <= 6;
create index i_up on t28922_obj (o);
create index i_down on t28922_obj (o desc);
create unique index u_both on t28922_obj (o desc, i);
insert into t28922_obj select r.id, r from t28922_ref r;
-- must fail: repeats a key of u_both
insert into t28922_obj select r.id, r from t28922_ref r where r.id = 1;
update t28922_obj set i = i + 100 where o.id in (2, 5);
delete from t28922_obj where o.id = 3;
-- r.id instead of k.o: an OID differs from run to run. ORDERED USE_NL: k is read for each r through the index
--@queryplan
select /*+ ORDERED USE_NL */ k.i, r.id from t28922_ref r, t28922_obj k where k.o = r and r.id <= 3 using index k.i_up order by k.i;
--@queryplan
select /*+ ORDERED USE_NL */ k.i, r.id from t28922_ref r, t28922_obj k where k.o = r and r.id <= 3 using index k.i_down order by k.i;
--@queryplan
select /*+ ORDERED USE_NL */ k.i, r.id from t28922_ref r, t28922_obj k where k.o = r and r.id <= 3 and k.i > 0 using index k.u_both order by k.i;
select /*+ ORDERED USE_NL */ k.i, r.id from t28922_ref r, t28922_obj k where k.o = r and r.id <= 3 using index none order by k.i;
select i, o.id from t28922_obj order by i;


evaluate 'Case 4: UPDATE through mixed directions, NULL, a function index, a filtered index and a prefix index; result = the rows of the twin';
create table t28922_mix (id int primary key, a int, b varchar(20), c numeric(10,2), e enum ('x', 'y', 'z'), h varchar(200));
create unique index u_ab on t28922_mix (a, b desc);
create index i_bca on t28922_mix (b desc, c, a desc);
create index i_ec on t28922_mix (e, c desc);
create index i_fn on t28922_mix (a, upper(b));
create index i_filter on t28922_mix (c, a) where a > 10;
create index i_prefix on t28922_mix (h(5));
insert into t28922_mix select i, i, 'k' || i, i / 4.0, 1 + mod(i, 3), 'h' || (i + 1000) || repeat('p', 50) from t28922_seq where i <= 12;
update t28922_mix set b = 'X' || b, h = 'q' || h where mod(id, 3) = 0;
update t28922_mix set a = a + 10, e = 'z' where mod(id, 4) = 0;
update t28922_mix set c = null, b = null where id in (1, 7);
-- must fail: repeats the key of row 5 in u_ab
update t28922_mix set a = 5, b = 'k5' where id = 6;
-- the key of i_prefix stays the same: it holds only the first 5 characters of h
update t28922_mix set h = h || '!' where id = 2;
--@queryplan
select id, a, b from t28922_mix where a >= 5 and b >= 'A' using index u_ab order by id;
select id, a, b from t28922_mix where a >= 5 and b >= 'A' using index none order by id;
-- rows 1 and 7 have a NULL b, which no range of b returns
select id, a, b, c from t28922_mix where a > 0 using index u_ab order by id;
select id, a, b, c from t28922_mix where a > 0 using index none order by id;
--@queryplan
select id, a, b, c from t28922_mix where b >= 'X' and c > 1 using index i_bca order by id;
select id, a, b, c from t28922_mix where b >= 'X' and c > 1 using index none order by id;
--@queryplan
select id, e, c from t28922_mix where e = 'z' and c > 0 using index i_ec order by id;
select id, e, c from t28922_mix where e = 'z' and c > 0 using index none order by id;
--@queryplan
select id, a, b from t28922_mix where a > 2 and upper(b) >= 'XK' using index i_fn order by id;
select id, a, b from t28922_mix where a > 2 and upper(b) >= 'XK' using index none order by id;
--@queryplan
select id, a, c from t28922_mix where c > 0 and a > 10 using index i_filter order by id;
select id, a, c from t28922_mix where c > 0 and a > 10 using index none order by id;
--@queryplan
select id, left(h, 7), length(h) from t28922_mix where h >= 'h1002' using index i_prefix order by id;
select id, left(h, 7), length(h) from t28922_mix where h >= 'h1002' using index none order by id;


evaluate 'Case 5: an index dropped and created again under its name with other columns and directions; result = the rows of the twin';
create table t28922_again (id int primary key, a int, b varchar(20), d datetime);
insert into t28922_again select i, i, 'b' || i, adddate(datetime'2026-01-01 00:00:00', i) from t28922_seq where i <= 6;
create unique index u_name on t28922_again (a, b);
update t28922_again set a = a + 10, b = b || '1' where id <= 2;
select id, a, b from t28922_again where a > 0 and b > '' using index u_name order by id;
select id, a, b from t28922_again where a > 0 and b > '' using index none order by id;
drop index u_name on t28922_again;
create unique index u_name on t28922_again (d desc, a);
select key_order, key_attr_name, asc_desc from db_index_key where class_name = 't28922_again' and index_name = 'u_name' order by key_order;
update t28922_again set d = adddate(d, 100), a = a + 10 where id in (2, 3);
-- must fail: repeats the key of row 2
insert into t28922_again select 7, a, b, d from t28922_again where id = 2;
--@queryplan
select id, a, d from t28922_again where d > datetime'2026-01-03 00:00:00' and a > 0 using index u_name order by id;
select id, a, d from t28922_again where d > datetime'2026-01-03 00:00:00' and a > 0 using index none order by id;
drop index u_name on t28922_again;
create unique index u_name on t28922_again (b desc);
update t28922_again set b = b || '2' where id in (3, 4);
-- must fail: repeats the key of row 6
update t28922_again set b = 'b6' where id = 5;
--@queryplan
select id, b from t28922_again where b > 'b3' using index u_name order by id;
select id, b from t28922_again where b > 'b3' using index none order by id;


evaluate 'Case 6: a table dropped and created again under its name with other key types; result = the rows of the twin';
create table t28922_name (a int, b varchar(10));
create unique index u_name on t28922_name (a, b);
insert into t28922_name select i, 'n' || i from t28922_seq where i <= 4;
update t28922_name set a = -a where a <= 2;
select a, b from t28922_name where a < 4 and b > '' using index u_name order by a;
select a, b from t28922_name where a < 4 and b > '' using index none order by a;
drop table t28922_name;
create table t28922_name (a char(4), b bit varying(40));
create unique index u_name on t28922_name (a, b);
insert into t28922_name values ('1', X'01'), ('2', X'0102'), ('3', null);
-- must fail: repeats the first key
insert into t28922_name values ('1', X'01');
update t28922_name set a = '-1', b = X'ff' where a = '1';
--@queryplan
select a, b from t28922_name where a < '3' and b > X'00' using index u_name order by a;
select a, b from t28922_name where a < '3' and b > X'00' using index none order by a;


evaluate 'Case 7: ALTER of an indexed column, with an UPDATE before the commit and after it, at READ COMMITTED; result = the rows of the twin';
set transaction isolation level read committed;
drop table if exists t28922_alt;
create table t28922_alt (id int primary key, a int, v varchar(5));
create unique index u_av on t28922_alt (a, v desc);
insert into t28922_alt select i, i, 'v' || i from t28922_seq where i <= 5;
autocommit off;
update t28922_alt set v = v || 'a' where id = 1;
alter table t28922_alt modify v varchar(30);
update t28922_alt set v = v || '_longer_than_before' where id in (1, 2);
select id, a, v from t28922_alt where a >= 1 and v > '' using index u_av order by id;
select id, a, v from t28922_alt where a >= 1 and v > '' using index none order by id;
commit;
select id, a, v from t28922_alt where a >= 1 and v > '' using index u_av order by id;
select id, a, v from t28922_alt where a >= 1 and v > '' using index none order by id;
update t28922_alt set v = v || '_after' where id in (2, 3);
alter table t28922_alt modify a bigint;
update t28922_alt set a = a + 3000000000 where id >= 3;
commit;
autocommit on;
set transaction isolation level read committed;
-- must fail: repeats the key of row 4
insert into t28922_alt values (6, 3000000004, 'v4');
--@queryplan
select id, a, v from t28922_alt where a >= 1 and v > '' using index u_av order by id;
select id, a, v from t28922_alt where a >= 1 and v > '' using index none order by id;


evaluate 'Case 8: ALTER of an indexed column, with an UPDATE before the commit and after it, at REPEATABLE READ; result = the rows of the twin';
set transaction isolation level repeatable read;
drop table if exists t28922_alt;
create table t28922_alt (id int primary key, a int, v varchar(5));
create unique index u_av on t28922_alt (a, v desc);
insert into t28922_alt select i, i, 'v' || i from t28922_seq where i <= 5;
autocommit off;
update t28922_alt set v = v || 'a' where id = 1;
alter table t28922_alt modify v varchar(30);
update t28922_alt set v = v || '_longer_than_before' where id in (1, 2);
select id, a, v from t28922_alt where a >= 1 and v > '' using index u_av order by id;
select id, a, v from t28922_alt where a >= 1 and v > '' using index none order by id;
commit;
select id, a, v from t28922_alt where a >= 1 and v > '' using index u_av order by id;
select id, a, v from t28922_alt where a >= 1 and v > '' using index none order by id;
update t28922_alt set v = v || '_after' where id in (2, 3);
alter table t28922_alt modify a bigint;
update t28922_alt set a = a + 3000000000 where id >= 3;
commit;
autocommit on;
set transaction isolation level read committed;
-- must fail: repeats the key of row 4
insert into t28922_alt values (6, 3000000004, 'v4');
--@queryplan
select id, a, v from t28922_alt where a >= 1 and v > '' using index u_av order by id;
select id, a, v from t28922_alt where a >= 1 and v > '' using index none order by id;


evaluate 'Case 9: ALTER and new index directions rolled back, then UPDATE, at READ COMMITTED; result = the old directions and the rows of the twin';
set transaction isolation level read committed;
create table t28922_back (id int primary key, a int, v varchar(20), n numeric(8,2));
create unique index u_avn on t28922_back (a, v desc, n);
insert into t28922_back select i, i, 'v' || i, i from t28922_seq where i <= 5;
autocommit off;
update t28922_back set a = a + 10 where id = 1;
alter table t28922_back modify n numeric(12,4);
drop index u_avn on t28922_back;
create unique index u_avn on t28922_back (a desc, v, n desc);
select key_order, key_attr_name, asc_desc from db_index_key where class_name = 't28922_back' and index_name = 'u_avn' order by key_order;
update t28922_back set v = v || 'r', n = n + 0.0001 where id <= 3;
select id, a, v, n from t28922_back where a > 0 and v > '' using index u_avn order by id;
select id, a, v, n from t28922_back where a > 0 and v > '' using index none order by id;
rollback;
select key_order, key_attr_name, asc_desc from db_index_key where class_name = 't28922_back' and index_name = 'u_avn' order by key_order;
select id, a, v, n from t28922_back where a > 0 and v > '' using index u_avn order by id;
select id, a, v, n from t28922_back where a > 0 and v > '' using index none order by id;
update t28922_back set v = v || 'k', n = n + 0.5 where id in (2, 3);
-- must fail: repeats the key of row 4
insert into t28922_back values (6, 4, 'v4', 4);
commit;
autocommit on;
set transaction isolation level read committed;
--@queryplan
select id, a, v, n from t28922_back where a > 0 and v > '' using index u_avn order by id;
select id, a, v, n from t28922_back where a > 0 and v > '' using index none order by id;


evaluate 'Case 10: Case 9 at REPEATABLE READ; result = the old directions and the rows of the twin';
-- continues with the rows that Case 9 left
set transaction isolation level repeatable read;
autocommit off;
update t28922_back set a = a + 10 where id = 1;
alter table t28922_back modify n numeric(12,4);
drop index u_avn on t28922_back;
create unique index u_avn on t28922_back (a desc, v, n desc);
select key_order, key_attr_name, asc_desc from db_index_key where class_name = 't28922_back' and index_name = 'u_avn' order by key_order;
update t28922_back set v = v || 'r', n = n + 0.0001 where id <= 3;
select id, a, v, n from t28922_back where a > 0 and v > '' using index u_avn order by id;
select id, a, v, n from t28922_back where a > 0 and v > '' using index none order by id;
rollback;
select key_order, key_attr_name, asc_desc from db_index_key where class_name = 't28922_back' and index_name = 'u_avn' order by key_order;
select id, a, v, n from t28922_back where a > 0 and v > '' using index u_avn order by id;
select id, a, v, n from t28922_back where a > 0 and v > '' using index none order by id;
update t28922_back set v = v || 'k', n = n + 0.5 where id in (2, 3);
-- must fail: repeats the key of row 4
insert into t28922_back values (6, 4, 'v4', 4);
commit;
autocommit on;
set transaction isolation level read committed;
select id, a, v, n from t28922_back where a > 0 and v > '' using index u_avn order by id;
select id, a, v, n from t28922_back where a > 0 and v > '' using index none order by id;


evaluate 'Case 11: Case 9 at SERIALIZABLE; result = the old directions and the rows of the twin';
-- continues with the rows that Case 10 left
set transaction isolation level serializable;
autocommit off;
update t28922_back set a = a + 10 where id = 1;
alter table t28922_back modify n numeric(12,4);
drop index u_avn on t28922_back;
create unique index u_avn on t28922_back (a desc, v, n desc);
select key_order, key_attr_name, asc_desc from db_index_key where class_name = 't28922_back' and index_name = 'u_avn' order by key_order;
update t28922_back set v = v || 'r', n = n + 0.0001 where id <= 3;
select id, a, v, n from t28922_back where a > 0 and v > '' using index u_avn order by id;
select id, a, v, n from t28922_back where a > 0 and v > '' using index none order by id;
rollback;
select key_order, key_attr_name, asc_desc from db_index_key where class_name = 't28922_back' and index_name = 'u_avn' order by key_order;
select id, a, v, n from t28922_back where a > 0 and v > '' using index u_avn order by id;
select id, a, v, n from t28922_back where a > 0 and v > '' using index none order by id;
update t28922_back set v = v || 'k', n = n + 0.5 where id in (2, 3);
-- must fail: repeats the key of row 4
insert into t28922_back values (6, 4, 'v4', 4);
commit;
autocommit on;
set transaction isolation level read committed;
select id, a, v, n from t28922_back where a > 0 and v > '' using index u_avn order by id;
select id, a, v, n from t28922_back where a > 0 and v > '' using index none order by id;


evaluate 'Case 12: a refused ALTER, then UPDATE; result = the error of the ALTER, then the rows of the twin';
-- continues with the rows that Case 11 left
-- must fail: v holds longer strings, and alter_table_change_type_strict, yes by default, refuses to cut them
alter table t28922_back modify v varchar(2);
select attr_name, prec from db_attribute where class_name = 't28922_back' and attr_name = 'v';
update t28922_back set v = v || 'z' where id in (4, 5);
select id, a, v, n from t28922_back where a > 0 and v > '' using index u_avn order by id;
select id, a, v, n from t28922_back where a > 0 and v > '' using index none order by id;


evaluate 'Case 13: foreign keys to a primary key with a DESC column, with two DELETEs of the parent; result = the rows of the twin';
create table t28922_par (a int, b varchar(10), constraint pk_par primary key (a, b desc));
create table t28922_ref_c (id int primary key, a int, b varchar(10), constraint fk_c foreign key (a, b) references t28922_par (a, b) on delete cascade);
create table t28922_ref_n (id int primary key, a int, b varchar(10), constraint fk_n foreign key (a, b) references t28922_par (a, b) on delete set null);
insert into t28922_par select i, 'p' || i from t28922_seq where i <= 8;
insert into t28922_ref_c select i, i, 'p' || i from t28922_seq where i <= 8;
insert into t28922_ref_n select i, i, 'p' || i from t28922_seq where i <= 8;
update t28922_ref_c set a = a + 1, b = 'p' || (a + 1) where id <= 3;
-- must fail: no such parent
update t28922_ref_c set b = 'none' where id = 4;
delete from t28922_par where a in (3, 5);
delete from t28922_par where a in (2, 7);
--@queryplan
select id, a, b from t28922_ref_c where a > 0 and b > '' using index fk_c order by id;
select id, a, b from t28922_ref_c where a > 0 and b > '' using index none order by id;
--@queryplan
select id, a, b from t28922_ref_n where a > 0 and b > '' using index fk_n order by id;
select id, a, b from t28922_ref_n where a > 0 and b > '' using index none order by id;
-- the rows whose parent is gone have a NULL key
select id, a, b from t28922_ref_n where a is null order by id;
--@queryplan
select a, b from t28922_par where a > 0 and b > '' using index pk_par order by a;
select a, b from t28922_par where a > 0 and b > '' using index none order by a;


evaluate 'Case 14: foreign keys to a partitioned parent; result = the rows of the twin';
create table t28922_hpar (a int, b int, constraint pk_hpar primary key (a, b desc)) partition by hash (a) partitions 4;
create table t28922_ref_p (id int primary key, a int, b int, constraint fk_p foreign key (a, b) references t28922_hpar (a, b));
insert into t28922_hpar select i, i * 10 from t28922_seq where i <= 8;
insert into t28922_ref_p select i, i, i * 10 from t28922_seq where i <= 8;
-- must fail: no such parent
insert into t28922_ref_p values (9, 9, 90);
-- must fail: repeats a key
insert into t28922_hpar values (3, 30);
update t28922_ref_p set a = 8, b = 80 where id in (1, 2);
-- must fail: rows 1, 2 and 8 refer to it
delete from t28922_hpar where a = 8;
delete from t28922_hpar where a in (1, 2);
--@queryplan
select id, a, b from t28922_ref_p where a > 2 and b > 0 using index fk_p order by id;
select id, a, b from t28922_ref_p where a > 2 and b > 0 using index none order by id;
--@queryplan
select a, b from t28922_hpar where a > 0 and b > 0 using index pk_hpar order by a;
select a, b from t28922_hpar where a > 0 and b > 0 using index none order by a;


evaluate 'Case 15: rows that move between partitions, read through a local index; result = the rows of the twin';
create table t28922_rng (a int, b varchar(10), c int) partition by range (c) (partition p_low values less than (100), partition p_mid values less than (1000), partition p_high values less than maxvalue);
create index i_cb on t28922_rng (c desc, b);
create unique index u_cab on t28922_rng (c, a desc, b);
insert into t28922_rng select i, 'r' || i, i * 60 from t28922_seq where i <= 6;
update t28922_rng set c = c + 900, b = b || 'm' where a in (1, 4);
update t28922_rng set c = 50, b = b || 'm' where a in (4, 6);
-- must fail: repeats the key that row 6 has after the update
insert into t28922_rng values (6, 'r6m', 50);
--@queryplan
select a, b, c from t28922_rng where c > 0 and b > '' using index i_cb order by a;
select a, b, c from t28922_rng where c > 0 and b > '' using index none order by a;
select a, b, c from t28922_rng partition (p_low) order by a;


evaluate 'Case 16: MERGE, REPLACE and ON DUPLICATE KEY UPDATE that change the key columns; result = the rows of the twin';
create table t28922_dml (id int primary key, a int, b char(5), c numeric(6,1));
create unique index u_ba on t28922_dml (b desc, a);
create index i_cb on t28922_dml (c desc, b);
create table t28922_src (id int primary key, a int, b char(5), c numeric(6,1));
insert into t28922_dml select i, i, 'd' || i, i from t28922_seq where i <= 6;
insert into t28922_src select i, i + 20, 's' || i, i + 0.5 from t28922_seq where i between 3 and 8;
merge into t28922_dml d using t28922_src s on (d.id = s.id)
  when matched then update set d.a = s.a, d.b = s.b, d.c = s.c
  when not matched then insert (id, a, b, c) values (s.id, s.a, s.b, s.c);
merge into t28922_dml d using t28922_src s on (d.id = s.id)
  when matched then update set d.a = d.a + 1, d.b = 't' || s.id, d.c = d.c + 1 where s.id <= 4;
insert into t28922_dml values (1, 1, 'new', 1), (9, 9, 'd9', 9) on duplicate key update a = a + 50, b = 'odku', c = c + 50;
-- the row repeats the key of row 2 in u_ba, not its primary key
insert into t28922_dml values (10, 2, 'd2', 1) on duplicate key update a = a + 60, b = 'odku', c = c + 60;
replace into t28922_dml values (5, 5, 'repl', 5), (11, 26, 's6', 6);
--@queryplan
select id, a, b, c from t28922_dml where b > 'd' and a > 0 using index u_ba order by id;
select id, a, b, c from t28922_dml where b > 'd' and a > 0 using index none order by id;
--@queryplan
select id, a, b, c from t28922_dml where c > 1 and b > '' using index i_cb order by id;
select id, a, b, c from t28922_dml where c > 1 and b > '' using index none order by id;


evaluate 'Case 17: a correlated subquery that opens the same index scan for each outer row; result = the rows of the twin';
create table t28922_in (id int, e enum ('v_one', 'v_two', 'v_three', 'v_four', 'v_five', 'v_six'), f bit(8), a int, b varchar(10));
create index i_inner_enum on t28922_in (e);
create index i_inner_bit on t28922_in (f desc);
create index i_inner_ab on t28922_in (a, b desc);
insert into t28922_in values (1, 1, X'01', 1, 'b1'), (2, 2, X'02', 2, 'b2'), (3, 3, X'03', 3, 'b3'), (4, 4, X'04', 4, 'b4'), (5, 5, X'05', 5, 'b5'), (6, 6, X'06', 6, 'b6');
create table t28922_out as select * from t28922_in;
-- NO_SUBQUERY_CACHE: a cached result would not open the scan again
set trace on;
select o.id, (select /*+ NO_SUBQUERY_CACHE */ i.id * 10 from t28922_in i where i.e = o.e using index i_inner_enum) from t28922_out o order by o.id;
show trace;
select o.id, (select /*+ NO_SUBQUERY_CACHE */ i.id * 10 from t28922_in i where i.e = o.e using index none) from t28922_out o order by o.id;
select o.id, (select /*+ NO_SUBQUERY_CACHE */ i.id * 10 from t28922_in i where i.f = o.f using index i_inner_bit) from t28922_out o order by o.id;
show trace;
select o.id, (select /*+ NO_SUBQUERY_CACHE */ i.id * 10 from t28922_in i where i.f = o.f using index none) from t28922_out o order by o.id;
select o.id, (select /*+ NO_SUBQUERY_CACHE */ i.b from t28922_in i where i.a = o.a and i.b = o.b using index i_inner_ab) from t28922_out o order by o.id;
show trace;
select o.id, (select /*+ NO_SUBQUERY_CACHE */ i.b from t28922_in i where i.a = o.a and i.b = o.b using index none) from t28922_out o order by o.id;
set trace off;


evaluate 'Case 18: key info and node info of indexes with more than one leaf page, and a covering scan; result = the key count, the first and the last key of the table, and the rows of the twin';
-- key_oid_count is the number of rows of a key
-- 3,000 rows with distinct keys of 80 to 90 bytes: 20 leaf pages in i_long_ec and 18 in i_long_f (SHOW INDEX CAPACITY), past the
-- one 16 KB page up to which the root page of an index is its only leaf, so that the root page is a non-leaf page
create table t28922_long (id int, c char(80), f bit(640), e enum ('p', 'q', 'r'));
insert into t28922_long select i, lpad(cast(i as varchar), 80, '0'), cast(lpad(hex(i), 160, '0') as bit(640)), 1 + mod(i, 3) from t28922_seq;
create index i_long_ec on t28922_long (e, c desc);
create index i_long_f on t28922_long (f desc);
select /*+ SELECT_KEY_INFO(i_long_ec) */ count(key_key), sum(key_oid_count) from t28922_long;
select count(distinct concat(cast(e as varchar), c)), count(*) from t28922_long;
select /*+ SELECT_KEY_INFO(i_long_f) */ count(key_key), sum(key_oid_count), min(key_key), max(key_key) from t28922_long;
select count(distinct f), count(*), min(f), max(f) from t28922_long;
select /*+ SELECT_BTREE_NODE_INFO(i_long_ec) */ min(bt_node_type), max(bt_node_type) from t28922_long;
select /*+ SELECT_BTREE_NODE_INFO(i_long_f) */ min(bt_node_type), max(bt_node_type) from t28922_long;
-- i_long_f is DESC: the first leaf starts with the largest f and the last one ends with the smallest
select /*+ SELECT_BTREE_NODE_INFO(i_long_f) */ max(bt_node_first_key), min(bt_node_last_key) from t28922_long where bt_node_type = 'leaf';
-- a covering scan: the index holds every column that the query reads
--@queryplan
select e, min(c), max(c), count(*) from t28922_long where e >= 'p' group by e using index i_long_ec order by e;
select e, min(c), max(c), count(*) from t28922_long where e >= 'p' group by e using index none order by e;


evaluate 'Case 19: a date bound to a session variable, then writes through a VARCHAR key; result = the bound values, then the rows of the twin';
-- storing a date in a session variable used to change the built-in VARCHAR type, which the server also uses for index keys
create table t28922_date (a varchar(10), constraint pk_date primary key (a));
insert into t28922_date select 's' || i from t28922_seq where i <= 3;
prepare st28922_d from 'select @v28922_d := ? from db_root';
execute st28922_d using date'2026-01-02';
prepare st28922_t from 'select @v28922_t := ? from db_root';
execute st28922_t using timestamp'2026-01-02 03:04:05';
select @v28922_d, @v28922_t;
insert into t28922_date values ('s4');
-- must fail: repeats the key
insert into t28922_date values ('s4');
update t28922_date set a = a || 'u' where a in ('s1', 's4');
delete from t28922_date where a = 's2';
--@queryplan
select a from t28922_date where a > '' using index pk_date order by a;
select a from t28922_date where a > '' using index none order by a;
deallocate prepare st28922_d;
deallocate prepare st28922_t;
drop variable @v28922_d, @v28922_t;


evaluate 'Case 20: keys that are equal in the collation before a DDL and differ in the one after it; result = the rows of the twin';
-- UPDATE changes an index only when the old and the new key differ in the type of the key. 'def' and 'DEF' are equal in
-- utf8_en_ci and differ in utf8_bin, so a type kept from before the DDL would leave the old key in the index.
create table t28922_coll (id int primary key, a int, b varchar(10) collate utf8_en_ci, c varchar(10) collate utf8_bin);
create index i_coll on t28922_coll (a, b);
insert into t28922_coll values (1, 1, 'abc', 'ghi'), (2, 2, 'def', 'jkl');
update t28922_coll set b = 'xyz' where id = 1;
alter table t28922_coll modify b varchar(10) collate utf8_bin;
update t28922_coll set b = upper(b) where id = 2;
--@queryplan
select id, a, b from t28922_coll where a = 2 and b = 'DEF' using index i_coll order by id;
select id, a, b from t28922_coll where a = 2 and b = 'DEF' using index none order by id;
-- the same with an index created again under its name: (a, b) with b in utf8_en_ci, then (a, c) with c in utf8_bin
alter table t28922_coll modify b varchar(10) collate utf8_en_ci;
update t28922_coll set b = 'pqr' where id = 1;
drop index i_coll on t28922_coll;
create index i_coll on t28922_coll (a, c);
update t28922_coll set c = upper(c) where id = 2;
--@queryplan
select id, a, c from t28922_coll where a = 2 and c = 'JKL' using index i_coll order by id;
select id, a, c from t28922_coll where a = 2 and c = 'JKL' using index none order by id;


drop table if exists t28922_near_a, t28922_near_b, t28922_near_c, t28922_near_d, t28922_long, t28922_date, t28922_coll, t28922_one, t28922_obj, t28922_ref, t28922_mix;
drop table if exists t28922_again, t28922_name, t28922_alt, t28922_back, t28922_ref_c, t28922_ref_n, t28922_par;
drop table if exists t28922_ref_p, t28922_hpar, t28922_rng, t28922_dml, t28922_src, t28922_in, t28922_out, t28922_seq;
