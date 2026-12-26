/**
 *  This test case verifies CBRD-26587: (Phase-2) UUID_FORMAT function support
 *
 *  UUID_FORMAT turns a BIT(128) value or a 32-hex-character string into the
 *  uppercase 8-4-4-4-12 form. The spec allows a function index on it, gives the
 *  result of a string input the codeset and the collation of that string, and
 *  accepts a BIT value only when it holds exactly 128 bits. The result of a BIT
 *  input takes the system codeset and collation. 02_uuid_format.sql checks the
 *  formatting itself, and this file checks these points.
 *
 *  Coverage:
 *    Case 1:  a function index on UUID_FORMAT of a BIT(128) column serves equality and range lookups
 *    Case 2:  a function index on UUID_FORMAT of CHAR(32) and VARCHAR columns maps the lowercase, uppercase and hyphenated forms of one UUID to one key
 *    Case 3:  the function index follows UPDATE and DELETE - the old key no longer finds the updated row, the new key finds it, and the key of the deleted row finds nothing
 *    Case 4:  an INSERT or UPDATE of a value that UUID_FORMAT rejects fails and changes neither the table nor the index
 *    Case 5:  a string input gives a result in its own codeset and collation, and a BIT input in the system codeset and collation
 *    Case 6:  the collation of the input decides how the result compares - equal under utf8_en_ci, not equal under utf8_bin, where the function index gives the same rows as a scan
 *    Case 7:  a BIT input must hold exactly 128 bits - BIT(120), BIT(121), BIT(127), BIT(129) and BIT VARYING(127) fail with an error, BIT(128) and BIT VARYING(128) pass
 */

drop table if exists t_uf_bit, t_uf_str, t_uf_coll;

-- Case 1, Case 2 and Case 6 follow each index lookup with a twin that uses no index:
-- the two results must match row by row.

evaluate 'Case 1: a function index on UUID_FORMAT of a BIT(128) column serves equality and range lookups';
-- t_uf_bit and t_uf_str have no primary key: with one on id, ORDER BY id
-- makes the optimizer scan that key, and the plan no longer shows the function index.
create table t_uf_bit (id int, b bit(128));
insert into t_uf_bit values (1, X'0123456789ABCDEF0123456789ABCDEF');
insert into t_uf_bit values (2, X'FEDCBA9876543210FEDCBA9876543210');
insert into t_uf_bit values (3, X'A0A0A0A0B1B1C2C2D3D3E4E4E4E4E4E4');
insert into t_uf_bit values (4, null);
create index i_uf_bit on t_uf_bit (uuid_format(b));
--@queryplan
select id, uuid_format(b) from t_uf_bit where uuid_format(b) = '01234567-89AB-CDEF-0123-456789ABCDEF' order by id;
select id, uuid_format(b) from t_uf_bit where uuid_format(b) = '01234567-89AB-CDEF-0123-456789ABCDEF' using index none order by id;
--@queryplan
select id, uuid_format(b) from t_uf_bit where uuid_format(b) between 'A' and 'G' order by id;
select id, uuid_format(b) from t_uf_bit where uuid_format(b) between 'A' and 'G' using index none order by id;
-- UUID_FORMAT of a NULL BIT value is NULL
select id from t_uf_bit where uuid_format(b) is null order by id;

evaluate 'Case 2: lowercase, uppercase and hyphenated forms of one UUID share one key of the function index';
create table t_uf_str (id int, c char(32), v varchar(64));
insert into t_uf_str values (1, '0123456789abcdef0123456789abcdef', '01234567-89ab-cdef-0123-456789abcdef');
insert into t_uf_str values (2, '0123456789ABCDEF0123456789ABCDEF', '0123456789ABCDEF0123456789ABCDEF');
insert into t_uf_str values (3, 'fedcba9876543210fedcba9876543210', 'FEDCBA98-7654-3210-FEDC-BA9876543210');
insert into t_uf_str values (4, null, null);
create index i_uf_chr on t_uf_str (uuid_format(c));
create index i_uf_vch on t_uf_str (uuid_format(v));
--@queryplan
select id, c from t_uf_str where uuid_format(c) = '01234567-89AB-CDEF-0123-456789ABCDEF' order by id;
select id, c from t_uf_str where uuid_format(c) = '01234567-89AB-CDEF-0123-456789ABCDEF' using index none order by id;
--@queryplan
select id, v from t_uf_str where uuid_format(v) = '01234567-89AB-CDEF-0123-456789ABCDEF' order by id;
select id, v from t_uf_str where uuid_format(v) = '01234567-89AB-CDEF-0123-456789ABCDEF' using index none order by id;
select id, uuid_format(c), uuid_format(v) from t_uf_str order by id;

-- Case 3 and Case 4 read t_uf_str as Case 2 left it, and force the function
-- index so that each lookup reads the keys that the DML left in it.

evaluate 'Case 3: the function index follows UPDATE and DELETE - the old key no longer finds the updated row, the new key finds it, and the key of the deleted row finds nothing';
update t_uf_str set c = 'aaaaaaaabbbbccccddddeeeeeeeeeeee' where id = 2;
delete from t_uf_str where id = 3;
select id, c from t_uf_str where uuid_format(c) = '01234567-89AB-CDEF-0123-456789ABCDEF' using index i_uf_chr(+) order by id;
select id, c from t_uf_str where uuid_format(c) = 'AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE' using index i_uf_chr(+) order by id;
select id, c from t_uf_str where uuid_format(c) = 'FEDCBA98-7654-3210-FEDC-BA9876543210' using index i_uf_chr(+) order by id;
select id, v from t_uf_str where uuid_format(v) = 'FEDCBA98-7654-3210-FEDC-BA9876543210' using index i_uf_vch(+) order by id;

evaluate 'Case 4: DML of a value that UUID_FORMAT rejects fails with an error and changes nothing';
insert into t_uf_str values (5, 'zz', null);
insert into t_uf_str values (6, null, '0123456789abcdef0123456789abcdeg');
update t_uf_str set v = 'not-a-uuid' where id = 1;
select id, c, v from t_uf_str order by id;
select id, v from t_uf_str where uuid_format(v) = '01234567-89AB-CDEF-0123-456789ABCDEF' using index i_uf_vch(+) order by id;

evaluate 'Case 5: a string input gives a result in its own codeset and collation, and a BIT input in the system codeset and collation';
select charset(uuid_format(_utf8'0123456789abcdef0123456789abcdef')) cs_utf8,
       collation(uuid_format(_utf8'0123456789abcdef0123456789abcdef')) co_utf8;
select charset(uuid_format(_euckr'0123456789abcdef0123456789abcdef')) cs_euckr,
       collation(uuid_format(_euckr'0123456789abcdef0123456789abcdef')) co_euckr;
select charset(uuid_format(_iso88591'0123456789abcdef0123456789abcdef')) cs_iso,
       collation(uuid_format(_iso88591'0123456789abcdef0123456789abcdef')) co_iso;
select charset(uuid_format(_binary'0123456789abcdef0123456789abcdef')) cs_bin,
       collation(uuid_format(_binary'0123456789abcdef0123456789abcdef')) co_bin;
select collation(uuid_format(_utf8'0123456789abcdef0123456789abcdef' collate utf8_en_ci)) co_en_ci,
       collation(uuid_format(_utf8'0123456789abcdef0123456789abcdef' collate utf8_ko_cs)) co_ko_cs;
create table t_uf_coll (id int primary key, c_ci char(32) collate utf8_en_ci, c_bin char(32) collate utf8_bin, c_kr varchar(32) charset euckr);
insert into t_uf_coll values (1, '0123456789abcdef0123456789abcdef', '0123456789abcdef0123456789abcdef', '0123456789abcdef0123456789abcdef');
insert into t_uf_coll values (2, 'FEDCBA9876543210FEDCBA9876543210', 'FEDCBA9876543210FEDCBA9876543210', 'FEDCBA9876543210FEDCBA9876543210');
select collation(uuid_format(c_ci)) co_ci, collation(uuid_format(c_bin)) co_bin, charset(uuid_format(c_kr)) cs_kr, collation(uuid_format(c_kr)) co_kr from t_uf_coll where id = 1;
-- A BIT value has no codeset of its own. The system codeset comes from the
-- locale of the database, which CTP creates with en_US.utf8. The second query reads
-- t_uf_bit from Case 1.
select charset(uuid_format(X'0123456789ABCDEF0123456789ABCDEF')) cs_bit_lit,
       collation(uuid_format(X'0123456789ABCDEF0123456789ABCDEF')) co_bit_lit;
select charset(uuid_format(b)) cs_bit_col, collation(uuid_format(b)) co_bit_col from t_uf_bit where id = 1;

-- Case 6 reads t_uf_coll from Case 5. UUID_FORMAT returns uppercase, so a
-- lowercase literal matches only under a case-insensitive collation. t_uf_coll has
-- a primary key on id, so the lookups force the function index. The optimizer uses
-- no index of a utf8_en_ci column, so the forced i_uf_ci still gives a sequential
-- scan, and that lookup has no twin.

evaluate 'Case 6: the collation of the input decides how the result compares - equal under utf8_en_ci, not equal under utf8_bin, where the function index gives the same rows as a scan';
select uuid_format(_utf8'0123456789abcdef0123456789abcdef' collate utf8_en_ci) = '01234567-89ab-cdef-0123-456789abcdef' en_ci_eq,
       uuid_format(_utf8'0123456789abcdef0123456789abcdef' collate utf8_bin) = '01234567-89ab-cdef-0123-456789abcdef' bin_eq;
create index i_uf_ci on t_uf_coll (uuid_format(c_ci));
create index i_uf_bin on t_uf_coll (uuid_format(c_bin));
--@queryplan
select id, uuid_format(c_ci) from t_uf_coll where uuid_format(c_ci) = 'fedcba98-7654-3210-fedc-ba9876543210' using index i_uf_ci(+) order by id;
--@queryplan
select id, uuid_format(c_bin) from t_uf_coll where uuid_format(c_bin) = 'fedcba98-7654-3210-fedc-ba9876543210' using index i_uf_bin(+) order by id;
select id, uuid_format(c_bin) from t_uf_coll where uuid_format(c_bin) = 'fedcba98-7654-3210-fedc-ba9876543210' using index none order by id;
--@queryplan
select id, uuid_format(c_bin) from t_uf_coll where uuid_format(c_bin) = 'FEDCBA98-7654-3210-FEDC-BA9876543210' using index i_uf_bin(+) order by id;
select id, uuid_format(c_bin) from t_uf_coll where uuid_format(c_bin) = 'FEDCBA98-7654-3210-FEDC-BA9876543210' using index none order by id;

evaluate 'Case 7: a BIT input must hold exactly 128 bits - BIT(120), BIT(121), BIT(127), BIT(129) and BIT VARYING(127) fail with an error, BIT(128) and BIT VARYING(128) pass';
select uuid_format(cast(X'0123456789ABCDEF0123456789ABCDEF' as bit(120))) b120;
select uuid_format(cast(X'0123456789ABCDEF0123456789ABCDEF' as bit(121))) b121;
select uuid_format(cast(X'0123456789ABCDEF0123456789ABCDEF' as bit(127))) b127;
select uuid_format(cast(X'0123456789ABCDEF0123456789ABCDEF' as bit(128))) b128;
select uuid_format(cast(X'0123456789ABCDEF0123456789ABCDEF' as bit varying(128))) bv128;
select uuid_format(cast(X'0123456789ABCDEF0123456789ABCDEF00' as bit(129))) b129;
select uuid_format(cast(X'0123456789ABCDEF0123456789ABCDEF' as bit varying(127))) bv127;

drop table t_uf_bit, t_uf_str, t_uf_coll;
