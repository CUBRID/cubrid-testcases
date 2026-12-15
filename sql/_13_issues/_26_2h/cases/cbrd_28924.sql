/**
 *  This test case verifies CBRD-28924: the prefix key of an index page split of an euckr_bin string sorted below
 *  the lower key when the two keys differed by a space, an EUC space (0xA1A1) or a NUL
 *
 *  The comparison of euckr_bin weighs a space, an EUC space and a NUL inside a string as zero, so the order of two
 *  keys that differ only there is decided by a later character. The prefix key stopped at the first character
 *  that differed by its bytes, so it could sort below the lower key, and a search through the index went to the
 *  wrong page and missed the row. After a key that ended there, the prefix also took a NUL as a character that
 *  sorts above it. A descending index could take a prefix of the higher key that compares equal to that key when
 *  only a NUL followed the prefix. The fix finds the common part by the weights of the comparison.
 *
 *  Cases 1 to 9 call index_prefix () on two keys and print the prefix with its order against both keys. Before
 *  the fix a debug server went down in Case 1, and a release build printed 0 in Cases 1 to 5 and 7 to 9.
 *  Cases 10 to 12 build an index whose leaf pages split between such keys and search every key through it.
 *
 *  Coverage:
 *    Case 1: a space against an EUC space, the example of the issue
 *    Case 2: an EUC space against a space
 *    Case 3: a space against a NUL
 *    Case 4: a NUL against a space
 *    Case 5: a key against the same key followed by a NUL and more
 *    Case 6: two Hangul characters that differ in the second byte
 *    Case 7: a space against an EUC space after a Hangul character whose second byte is 0xA1
 *    Case 8: a descending index, an EUC space against a space
 *    Case 9: a descending index, the higher key ends in a NUL after the character that differs
 *    Case 10: inserts into an index split leaf pages between a key with a space and one with an EUC space
 *    Case 11: the same with a descending index
 *    Case 12: create index over the same rows
 */

evaluate 'Case 1: a space against an EUC space, the example of the issue - the prefix sorts above the lower key';
select hex (p), l < p, p <= r from (select l, r, index_prefix (l, r, 'a') p from (select chr (45217 using euckr) || cast (' ' as varchar(20) collate euckr_bin) || chr (45994 using euckr) || cast (' ' as varchar(20) collate euckr_bin) || cast ('x' as varchar(20) collate euckr_bin) l, chr (45217 using euckr) || chr (41377 using euckr) || chr (45994 using euckr) || chr (41377 using euckr) || cast ('y' as varchar(20) collate euckr_bin) r) a) x;
evaluate 'Case 2: an EUC space against a space';
select hex (p), l < p, p <= r from (select l, r, index_prefix (l, r, 'a') p from (select chr (45217 using euckr) || chr (41377 using euckr) || chr (45994 using euckr) || chr (41377 using euckr) || cast ('x' as varchar(20) collate euckr_bin) l, chr (45217 using euckr) || cast (' ' as varchar(20) collate euckr_bin) || chr (45994 using euckr) || cast (' ' as varchar(20) collate euckr_bin) || cast ('y' as varchar(20) collate euckr_bin) r) a) x;
evaluate 'Case 3: a space against a NUL';
select hex (p), l < p, p <= r from (select l, r, index_prefix (l, r, 'a') p from (select cast ('ab' as varchar(20) collate euckr_bin) || cast (' ' as varchar(20) collate euckr_bin) || cast ('x' as varchar(20) collate euckr_bin) l, cast ('ab' as varchar(20) collate euckr_bin) || chr (0 using euckr) || cast ('y' as varchar(20) collate euckr_bin) r) a) x;
evaluate 'Case 4: a NUL against a space';
select hex (p), l < p, p <= r from (select l, r, index_prefix (l, r, 'a') p from (select cast ('ab' as varchar(20) collate euckr_bin) || chr (0 using euckr) || cast ('x' as varchar(20) collate euckr_bin) l, cast ('ab' as varchar(20) collate euckr_bin) || cast (' ' as varchar(20) collate euckr_bin) || cast ('y' as varchar(20) collate euckr_bin) r) a) x;
evaluate 'Case 5: a key against the same key with a NUL and more after it';
select hex (p), l < p, p <= r from (select l, r, index_prefix (l, r, 'a') p from (select cast ('ab' as varchar(20) collate euckr_bin) l, cast ('ab' as varchar(20) collate euckr_bin) || chr (0 using euckr) || cast ('y' as varchar(20) collate euckr_bin) r) a) x;
evaluate 'Case 6: two Hangul characters that differ in the second byte';
select hex (p), l < p, p <= r from (select l, r, index_prefix (l, r, 'a') p from (select cast ('ab' as varchar(20) collate euckr_bin) || chr (45217 using euckr) || cast ('x' as varchar(20) collate euckr_bin) l, cast ('ab' as varchar(20) collate euckr_bin) || chr (45218 using euckr) || cast ('a' as varchar(20) collate euckr_bin) r) a) x;
evaluate 'Case 7: a space against an EUC space after a Hangul character whose second byte is the EUC space byte';
select hex (p), l < p, p <= r from (select l, r, index_prefix (l, r, 'a') p from (select chr (45217 using euckr) || cast (' ' as varchar(20) collate euckr_bin) || cast ('x' as varchar(20) collate euckr_bin) l, chr (45217 using euckr) || chr (41377 using euckr) || cast ('y' as varchar(20) collate euckr_bin) r) a) x;
evaluate 'Case 8: a descending index - an EUC space against a space';
select hex (p), l > p, p >= r from (select l, r, index_prefix (l, r, 'd') p from (select chr (45217 using euckr) || chr (41377 using euckr) || chr (45994 using euckr) || chr (41377 using euckr) || cast ('y' as varchar(20) collate euckr_bin) l, chr (45217 using euckr) || cast (' ' as varchar(20) collate euckr_bin) || chr (45994 using euckr) || cast (' ' as varchar(20) collate euckr_bin) || cast ('x' as varchar(20) collate euckr_bin) r) a) x;
evaluate 'Case 9: a descending index - the higher key ends in a NUL after the character that differs';
select hex (p), l > p, p >= r from (select l, r, index_prefix (l, r, 'd') p from (select cast ('abc' as varchar(20) collate euckr_bin) || chr (0 using euckr) l, cast ('aba' as varchar(20) collate euckr_bin) r) a) x;

-- 1000 numbers for the keys of Cases 10 to 12
drop table if exists t_28924_d;
drop table if exists t_28924_n;
create table t_28924_d (d int);
insert into t_28924_d values (0), (1), (2), (3), (4), (5), (6), (7), (8), (9);
create table t_28924_n (n int);
insert into t_28924_n select a.d * 100 + b.d * 10 + c.d + 1 from t_28924_d a, t_28924_d b, t_28924_d c;

-- Each number gets a key with a space and a key with an EUC space at the same place, about 300 bytes each, and
-- the 2000 rows go in in the order of the index, so that the leaf pages split between the two keys of a number.
drop table if exists t_28924_a;
create table t_28924_a (id int primary key, c varchar(1000) collate euckr_bin);
create index i_t_28924_a on t_28924_a (c);
evaluate 'Case 10: 2000 rows, every key found through the index and without it';
insert into t_28924_a select id, c from (select n * 2 id, cast ('k' || lpad (n, 5, '0') || ' ' || repeat ('b', 300) as varchar(1000) collate euckr_bin) c from t_28924_n union all select n * 2 + 1, cast ('k' || lpad (n, 5, '0') as varchar(1000) collate euckr_bin) || chr (41377 using euckr) || cast (repeat ('c', 300) as varchar(1000) collate euckr_bin) from t_28924_n) x order by id;
select count(*) from t_28924_a;
select count(*) from t_28924_a a where (select count(*) from t_28924_a b where b.c = a.c using index i_t_28924_a(+)) = 1;
select count(*) from t_28924_a a where (select count(*) from t_28924_a b where b.c = a.c using index none) = 1;

-- The keys of Case 10 with the EUC space first, in the order of a descending index
drop table if exists t_28924_b;
create table t_28924_b (id int primary key, c varchar(1000) collate euckr_bin);
create index i_t_28924_b on t_28924_b (c desc);
evaluate 'Case 11: a descending index - 2000 rows, every key found through the index and without it';
insert into t_28924_b select id, c from (select n * 2 id, cast ('k' || lpad (n, 5, '0') as varchar(1000) collate euckr_bin) || chr (41377 using euckr) || cast (repeat ('b', 300) as varchar(1000) collate euckr_bin) c from t_28924_n union all select n * 2 + 1, cast ('k' || lpad (n, 5, '0') || ' ' || repeat ('c', 300) as varchar(1000) collate euckr_bin) from t_28924_n) x order by id desc;
select count(*) from t_28924_b;
select count(*) from t_28924_b a where (select count(*) from t_28924_b b where b.c = a.c using index i_t_28924_b(+)) = 1;
select count(*) from t_28924_b a where (select count(*) from t_28924_b b where b.c = a.c using index none) = 1;

-- The rows of Case 10 go in first, and the index is built over them
drop table if exists t_28924_c;
create table t_28924_c (id int primary key, c varchar(1000) collate euckr_bin);
insert into t_28924_c select id, c from t_28924_a order by id;
evaluate 'Case 12: create index - 2000 rows, every key found through the index and without it';
create index i_t_28924_c on t_28924_c (c);
select count(*) from t_28924_c a where (select count(*) from t_28924_c b where b.c = a.c using index i_t_28924_c(+)) = 1;
select count(*) from t_28924_c a where (select count(*) from t_28924_c b where b.c = a.c using index none) = 1;

drop table t_28924_a;
drop table t_28924_b;
drop table t_28924_c;
drop table t_28924_n;
drop table t_28924_d;
