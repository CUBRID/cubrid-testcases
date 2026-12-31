/**
 *  This test case verifies CBRD-29605: NVL2 fails with data overflow when its third argument is longer than the other
 *  two
 *
 *  NVL2 returns its second argument when the first is not NULL and its third argument otherwise. The length of the
 *  result came from the first and the second argument, so a longer third argument did not fit in it. The fix takes
 *  the length from the second and the third argument. When their type is not the type of the result, the result has no
 *  fixed length, because the digits of a number are not the characters that its text needs.
 *  SESSIONTIMEZONE and DBTIMEZONE now declare that their result has no fixed length. Without it their length read as
 *  zero, which IF already took for its result.
 *
 *  In t_str, t_bit and t_num the row 1 has NULL in the first argument and the row 2 does not, so that each query
 *  returns the third argument for one row and the second argument for the other.
 *
 *  Coverage:
 *    Case 1:  a longer third argument of VARCHAR and CHAR columns is returned whole
 *    Case 2:  a longer third argument of BIT and BIT VARYING columns is returned whole
 *    Case 3:  a longer third argument is returned whole when every argument is a constant
 *    Case 4:  a third argument of another type is returned whole when the first two are short strings
 *    Case 5:  the lowest INTEGER and BIGINT are returned whole when the other arguments make the result a string
 *    Case 6:  a prepared query returns a longer third bind value whole
 *    Case 7:  arguments with a collation of their own return a longer third argument whole
 *    Case 8:  a search condition and an outer join read a longer third argument whole
 *    Case 9:  INSERT SELECT and UPDATE store a longer third argument whole
 *    Case 10: a view and CREATE TABLE AS SELECT take the length of the longer of the second and the third argument
 *    Case 11: a PL/CSQL function returns a longer third argument whole
 *    Case 12: NVL2 and IF return the name of the session time zone whole beside a shorter string
 */

drop view if exists v_len;
drop table if exists t_str, t_bit, t_num, t_ins, t_len;
create table t_str (id int primary key, var_short varchar (5), var_long varchar (20), chr_short char (3), chr_long char (8));
insert into t_str values (1, null, 'abcdefghij', null, '12345678'), (2, 'xy', 'abcdefghij', 'xyz', '12345678');
create table t_bit (id int primary key, bit_short bit (4), bit_long bit (16), var_bit bit varying (32));
insert into t_bit values (1, null, X'abcd', X'01234567'), (2, B'1010', X'abcd', X'01234567');
create table t_num (id int primary key, num_int int, num_big bigint, num_dec numeric (30, 5));
insert into t_num values (1, null, null, 1234567890.12345), (2, -2147483648, -9223372036854775808, 1234567890.12345);

evaluate 'Case 1: a longer third argument of VARCHAR and CHAR columns is returned whole';
select id, nvl2 (var_short, var_short, var_long) as var_col, nvl2 (var_short, var_short, 'a long constant') as var_const,
  nvl2 (chr_short, chr_short, chr_long) as chr_col
from t_str
order by id;

evaluate 'Case 2: a longer third argument of BIT and BIT VARYING columns is returned whole';
select id, nvl2 (bit_short, bit_short, bit_long) as bit_col, nvl2 (bit_short, bit_short, var_bit) as var_col
from t_bit
order by id;

evaluate 'Case 3: a longer third argument is returned whole when every argument is a constant';
select nvl2 (cast (null as varchar (5)), cast ('xy' as varchar (5)), 'abcdefghij') as var_const,
  nvl2 (cast (null as char (3)), cast ('xyz' as char (3)), cast ('12345678' as char (8))) as chr_const,
  nvl2 (cast (null as bit (4)), cast (B'1010' as bit (4)), cast (X'abcd' as bit (16))) as bit_const
from db_root;

evaluate 'Case 4: a third argument of another type is returned whole when the first two are short strings';
select s.id, nvl2 (s.var_short, s.var_short, s.id + 1000000) as int_text, nvl2 (s.chr_short, s.chr_short, n.num_dec) as dec_text,
  nvl2 (s.var_short, s.var_short, s.chr_long) as chr_text
from t_str s, t_num n
where n.id = s.id
order by s.id;

-- the lowest INTEGER has 10 digits and 11 characters, and the lowest BIGINT has 19 digits and 20 characters
evaluate 'Case 5: the lowest INTEGER and BIGINT are returned whole when the other arguments make the result a string';
select n.id, nvl2 (n.num_int, n.num_int, s.var_long) as int_first, nvl2 (n.num_big, n.num_big, s.var_long) as big_first,
  nvl2 (s.var_short, n.num_int, n.num_int) as int_both, nvl2 (s.var_short, n.num_big, n.num_big) as big_both
from t_num n, t_str s
where s.id = n.id
order by n.id;

evaluate 'Case 6: a prepared query returns a longer third bind value whole';
prepare q_cast from 'select nvl2 (cast (? as varchar (5)), cast (? as varchar (5)), cast (? as varchar (20))) as c from db_root';
execute q_cast using null, 'xy', 'abcdefghij';
execute q_cast using 'z', 'xy', 'abcdefghij';
deallocate prepare q_cast;
prepare q_mixed from 'select id, nvl2 (var_short, var_short, ?) as c from t_str order by id';
execute q_mixed using 'abcdefghij';
deallocate prepare q_mixed;

evaluate 'Case 7: arguments with a collation of their own return a longer third argument whole';
select id, nvl2 (var_short collate utf8_en_ci, var_short collate utf8_en_ci, var_long collate utf8_en_ci) as c,
  collation (nvl2 (var_short collate utf8_en_ci, var_short collate utf8_en_ci, var_long collate utf8_en_ci)) as coll
from t_str
order by id;

evaluate 'Case 8: a search condition and an outer join read a longer third argument whole';
select id from t_str where nvl2 (var_short, var_short, var_long) = 'abcdefghij' order by id;
select a.id, nvl2 (b.var_short, b.var_short, a.var_long) as c
from t_str a left outer join t_str b on b.id = a.id + 1
order by a.id;

evaluate 'Case 9: INSERT SELECT and UPDATE store a longer third argument whole';
create table t_ins (id int, val varchar (20));
insert into t_ins select id, nvl2 (var_short, var_short, var_long) from t_str;
select id, val from t_ins order by id;
update t_ins set val = null;
update t_ins i, t_str s set i.val = nvl2 (s.var_short, s.var_short, s.var_long) where i.id = s.id;
select id, val from t_ins order by id;

evaluate 'Case 10: a view and CREATE TABLE AS SELECT take the length of the longer of the second and the third argument';
create view v_len as
  select id, nvl2 (var_short, var_short, var_long) as third_long, nvl2 (var_short, var_long, var_short) as second_long,
    nvl2 (var_long, var_short, var_short) as first_long
  from t_str;
create table t_len as select * from v_len;
select class_name, attr_name, data_type, prec from db_attribute
where class_name in ('v_len', 't_len') and attr_name <> 'id'
order by class_name, attr_name;
select * from v_len order by id;
select * from t_len order by id;

evaluate 'Case 11: a PL/CSQL function returns a longer third argument whole';
create or replace function f_nvl2 (i_id int) return varchar as
  v_short varchar (5);
  v_long varchar (20);
  v_ret varchar (20);
begin
  select var_short, var_long into v_short, v_long from t_str where id = i_id;
  v_ret := nvl2 (v_short, v_short, v_long);
  return v_ret;
end;
select id, f_nvl2 (id) as c from t_str order by id;

evaluate 'Case 12: NVL2 and IF return the name of the session time zone whole beside a shorter string';
set timezone 'Asia/Seoul';
select id, nvl2 (var_short, sessiontimezone (), var_short) as nvl2_second, nvl2 (var_short, var_short, sessiontimezone ()) as nvl2_third,
  if (var_short is null, sessiontimezone (), var_short) as if_second
from t_str
order by id;
set timezone 'default';

drop function f_nvl2;
drop view v_len;
drop table t_str, t_bit, t_num, t_ins, t_len;
