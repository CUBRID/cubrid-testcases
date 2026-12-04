/**
 *  This test case verifies CBRD-26659: a record at the heap record limit after OOS, one byte past it, and B-tree keys on both sides of the in-page key limit
 *
 *  After the engine moves every eligible variable-length value out of row (OOS), the record
 *  that is left must fit in one heap page: on a 16 KB page a record may take up to 16236 bytes,
 *  counted with the full 32-byte MVCC header, and a longer record is rejected with
 *  ER_HEAP_OOS_OVERPASS_MAXOBJ_SIZE. A B-tree key shorter than 2043 bytes, one eighth of the
 *  16344-byte usable page, stays in the index page, and a longer key goes to an overflow page.
 *  Each case prints the lengths and the MD5 of the values, and the HAS_OOS flag of the record
 *  header, which the SELECT_RECORD_INFO hint returns as the value 8 in t_flags. Case 1 also prints
 *  the record type and the size of the record with the full MVCC header, and Case 3 prints the
 *  plan of each lookup through the unique index.
 *
 *  Coverage:
 *    Case 1:  a record of exactly 16236 bytes after its three VARBIT values move out of row is stored in one heap page
 *    Case 2:  one more byte of fixed-length data puts the record past the limit and the INSERT is rejected with an error
 *    Case 3:  a unique index over FORCE_OUTLINE VARBIT values of 2037, 2038 and 5107 bytes finds each value, and refuses a duplicate of the two longer ones with an error
 */

drop table if exists t_rec_at, t_rec_over, t_rec_keys;

evaluate 'Case 1: a record of exactly 16236 bytes after its three VARBIT values move out of row is stored in one heap page';
-- bit(128896) is 16112 bytes; with id and note (8 bytes), the full MVCC header (32 bytes), the variable offset table (8 bytes),
-- the bound bits (4 bytes), and three 24-byte OOS stubs, the record takes 16236 bytes, the limit of a heap record;
-- the VARBIT values of 1000, 1100, and 1200 bytes all move out of row, because the record stays above the inline target of 4060 bytes
-- SELECT_RECORD_INFO returns in t_length the record without the MVCC fields that it does not hold: the insert id, the delete id
-- and the previous-version LSA take 8 bytes each and are bits 0, 1 and 2 of t_flags, and vacuum removes the insert id at a time
-- of its own, so full_len, which is t_length + 8 * (3 - bit_count(t_flags & 7)), is the stable size of the record with the full
-- 32-byte MVCC header, the size that the limit of 16236 bytes counts; t_rectype 2 is a record that one heap page holds (REC_HOME)
create table t_rec_at (id int, note int, ballast bit(128896), c1 bit varying, c2 bit varying, c3 bit varying);
insert into t_rec_at values (1, 101, B'1', cast(concat(repeat('31', 500), repeat('32', 498), '3334') as bit varying), cast(concat(repeat('44', 550), repeat('45', 548), '4647') as bit varying), cast(concat(repeat('57', 600), repeat('58', 598), '595a') as bit varying));
select /*+ SELECT_RECORD_INFO */ id, note, bit_length(ballast) as ballast_bits, md5(ballast) as ballast_md5, octet_length(c1) as c1_octets, md5(c1) as c1_md5, octet_length(c2) as c2_octets, md5(c2) as c2_md5, octet_length(c3) as c3_octets, md5(c3) as c3_md5, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos, t_rectype as record_type, t_length + 8 * (3 - bit_count(t_flags & 7)) as full_len from t_rec_at order by id;

evaluate 'Case 2: one more byte of fixed-length data puts the record past the limit and the INSERT is rejected with ER_HEAP_OOS_OVERPASS_MAXOBJ_SIZE; result = error';
-- bit(128904) is 16113 bytes, one byte more than the ballast of Case 1, and the VARBIT values are the same
create table t_rec_over (id int, note int, ballast bit(128904), c1 bit varying, c2 bit varying, c3 bit varying);
insert into t_rec_over values (2, 202, B'0', cast(concat(repeat('31', 500), repeat('32', 498), '3334') as bit varying), cast(concat(repeat('44', 550), repeat('45', 548), '4647') as bit varying), cast(concat(repeat('57', 600), repeat('58', 598), '595a') as bit varying));
select count(*) as row_count from t_rec_over;

evaluate 'Case 3: a unique index over FORCE_OUTLINE VARBIT values of 2037, 2038 and 5107 bytes finds each value, and refuses a duplicate of the two longer ones with an error; result = error';
-- FORCE_OUTLINE puts every value of k out of row, so the index build reads each key from OOS;
-- a VARBIT key of N bytes, N of 32 or more, takes N + 5 bytes in the index, without padding, and a key of 2043 bytes or more
-- (BTREE_MAX_KEYLEN_INPAGE) goes to an overflow page, so the value of 2037 bytes gives a 2042-byte key that stays in the index
-- page, the value of 2038 bytes the shortest key that goes to an overflow page, and the value of 5107 bytes a key far above it
create table t_rec_keys (id int primary key, note int, k bit varying storage force_outline);
insert into t_rec_keys values (1, 101, cast(concat(repeat('31', 1018), repeat('32', 1017), '3334') as bit varying));
insert into t_rec_keys values (2, 202, cast(concat(repeat('31', 1019), repeat('32', 1017), '3334') as bit varying));
insert into t_rec_keys values (3, 303, cast(concat(repeat('31', 2553), repeat('32', 2552), '3334') as bit varying));
create unique index u_rec_keys_k on t_rec_keys (k);
select /*+ SELECT_RECORD_INFO */ id, note, octet_length(k) as k_octets, md5(k) as k_md5, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_rec_keys order by id;
-- each lookup reads the unique index, as its plan shows, and compares the whole key
--@queryplan
select id, note, octet_length(k) as k_octets, md5(k) as k_md5 from t_rec_keys where k = cast(concat(repeat('31', 1018), repeat('32', 1017), '3334') as bit varying) using index u_rec_keys_k(+);
--@queryplan
select id, note, octet_length(k) as k_octets, md5(k) as k_md5 from t_rec_keys where k = cast(concat(repeat('31', 1019), repeat('32', 1017), '3334') as bit varying) using index u_rec_keys_k(+);
--@queryplan
select id, note, octet_length(k) as k_octets, md5(k) as k_md5 from t_rec_keys where k = cast(concat(repeat('31', 2553), repeat('32', 2552), '3334') as bit varying) using index u_rec_keys_k(+);
-- the values of rows 2 and 3 once more, under new ids; unique_error_key_value is no by default, so each prints the plain unique violation error
insert into t_rec_keys values (4, 404, cast(concat(repeat('31', 1019), repeat('32', 1017), '3334') as bit varying));
insert into t_rec_keys values (5, 505, cast(concat(repeat('31', 2553), repeat('32', 2552), '3334') as bit varying));
select id, note, octet_length(k) as k_octets, md5(k) as k_md5 from t_rec_keys order by id;

drop table t_rec_at, t_rec_over, t_rec_keys;
