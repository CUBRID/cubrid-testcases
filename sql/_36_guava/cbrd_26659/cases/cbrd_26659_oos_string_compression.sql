/**
 *  This test case verifies CBRD-26659: OOS placement of a VARCHAR value whose stored size is decided after string compression
 *
 *  A record larger than the inline target of 4060 bytes on a 16 KB page moves its large
 *  variable-length values out of row (OOS). For a VARCHAR value the engine compares the
 *  stored size, which is the compressed size when the value compresses.
 *  Each case prints the length and the MD5 of each value, so that a value changed by the
 *  move shows in the answer file, and the HAS_OOS flag of the record header, which the
 *  SELECT_RECORD_INFO hint returns as the value 8 in t_flags.
 *
 *  Coverage:
 *    Case 1:  20000 repeated characters compress and stay in the row, and 9600 MD5 hex characters go out of row
 *    Case 2:  UPDATE replaces the two values, and the HAS_OOS flag of each row follows its new value
 */

drop table if exists t_oos_str, t_oos_seed;

-- the seed is 300 MD5 hex strings of 32 characters, concatenated: hex text barely compresses
create table t_oos_seed (s varchar);
insert into t_oos_seed with recursive r (n, s) as (select 1, cast(md5('s1') as varchar) union all select n + 1, concat(s, md5(concat('s', n + 1))) from r where n < 300) select s from r where n = 300;
select char_length(s), md5(s) from t_oos_seed;

-- row 1 is 20000 bytes before compression and far below 4060 bytes after it, row 2 is the seed, far above 4060 bytes after compression
create table t_oos_str (id int primary key, s varchar);

evaluate 'Case 1: 20000 repeated characters stay in the row and 9600 MD5 hex characters go out of row';
insert into t_oos_str values (1, repeat('a', 20000));
insert into t_oos_str select 2, s from t_oos_seed;
select /*+ SELECT_RECORD_INFO */ id, char_length(s), md5(s), case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_oos_str order by id;

evaluate 'Case 2: UPDATE replaces the two values and the HAS_OOS flag of each row follows its new value';
update t_oos_str set s = (select s from t_oos_seed) where id = 1;
update t_oos_str set s = repeat('b', 20000) where id = 2;
select /*+ SELECT_RECORD_INFO */ id, char_length(s), md5(s), case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_oos_str order by id;

drop table t_oos_str, t_oos_seed;
