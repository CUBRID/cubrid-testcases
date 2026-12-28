/**
 *  This test case verifies CBRD-28754: TZ_OFFSET and a COLLATE cast evaluated for every row
 *
 *  TZ_OFFSET asked the C library for the UTC offset of the server for every row, and a COLLATE cast
 *  copied its string for every row. The offset is now asked once an execution and the cast borrows the
 *  string of its operand. The cases check that the results stay the same where the borrowed string is
 *  read later than the row it came from - sort keys, group keys, aggregates, join keys, DISTINCT - and
 *  for strings long enough to be stored compressed.
 *
 *  Coverage:
 *    Case 1:  TZ_OFFSET of a column with regions and NULL gives one offset per region
 *    Case 2:  TZ_OFFSET of a column twice in one statement, in the list and in the filter
 *    Case 3:  TZ_OFFSET of an unknown region fails
 *    Case 4:  a COLLATE cast in the filter compares without case
 *    Case 5:  a COLLATE cast as a sort key and in the select list
 *    Case 6:  a COLLATE cast as a group key, with MIN and MAX of a COLLATE cast
 *    Case 7:  DISTINCT of a COLLATE cast
 *    Case 8:  a COLLATE cast as a join key and in a correlated subquery
 *    Case 9:  a COLLATE cast of strings long enough to be stored compressed
 *    Case 10: a COLLATE cast of CHAR and of NULL
 *    Case 11: a COLLATE cast over a CAST, where the borrowed string is the result of the node below
 */
drop table if exists t_28754, u_28754;

create table t_28754 (id int primary key, tz varchar (40), s varchar (20), c char (6), l varchar (2000));
insert into t_28754
select rownum,
       case mod (rownum, 4) when 0 then null when 1 then 'Asia/Seoul' when 2 then 'UTC' else 'Asia/Tokyo' end,
       case mod (rownum, 6) when 0 then 'apple' when 1 then 'APPLE' when 2 then 'Banana' when 3 then 'banana'
                            when 4 then null else 'Cherry' end,
       case mod (rownum, 3) when 0 then 'ab' when 1 then 'AB' else 'Cd' end,
       repeat (case mod (rownum, 2) when 0 then 'LongValue' else 'longvalue' end, 100) || mod (rownum, 5)
  from db_class x, db_class y limit 240;
create table u_28754 (k varchar (20));
insert into u_28754 values ('APPLE'), ('BANANA'), ('durian');

evaluate 'Case 1: TZ_OFFSET of a column with regions and NULL gives one offset per region';
select tz, tz_offset (tz), count (*) from t_28754 group by tz, tz_offset (tz) order by 1;

evaluate 'Case 2: TZ_OFFSET of a column twice in one statement, in the list and in the filter';
select count (*), min (tz_offset (tz)), max (tz_offset (tz)) from t_28754 where tz_offset (tz) = '+09:00';

evaluate 'Case 3: TZ_OFFSET of an unknown region fails';
select tz_offset (case when id = 7 then 'No/Such_Region' else tz end) from t_28754 where id between 5 and 9 order by id;

evaluate 'Case 4: a COLLATE cast in the filter compares without case';
select count (*) from t_28754 where s collate utf8_en_ci = 'apple';
select count (*) from t_28754 where s collate utf8_en_ci in ('BANANA', 'cherry');

evaluate 'Case 5: a COLLATE cast as a sort key and in the select list';
select id, s collate utf8_en_ci from t_28754 where id <= 12 order by s collate utf8_en_ci, id;

evaluate 'Case 6: a COLLATE cast as a group key, with MIN and MAX of a COLLATE cast';
select lower (s collate utf8_en_ci), count (*), min (id) from t_28754 group by s collate utf8_en_ci order by 1;
select lower (min (s collate utf8_en_ci)), lower (max (s collate utf8_en_ci)), count (s collate utf8_en_ci) from t_28754;

evaluate 'Case 7: DISTINCT of a COLLATE cast';
select count (*) from (select distinct s collate utf8_en_ci from t_28754) d;

evaluate 'Case 8: a COLLATE cast as a join key and in a correlated subquery';
select /*+ use_nl */ u.k, count (*) from u_28754 u, t_28754 t where t.s collate utf8_en_ci = u.k collate utf8_en_ci group by u.k order by 1;
select /*+ use_hash */ u.k, count (*) from u_28754 u, t_28754 t where t.s collate utf8_en_ci = u.k collate utf8_en_ci group by u.k order by 1;
select u.k, (select count (*) from t_28754 t where t.s collate utf8_en_ci = u.k collate utf8_en_ci) from u_28754 u order by 1;

evaluate 'Case 9: a COLLATE cast of strings long enough to be stored compressed';
select count (*), count (distinct l collate utf8_en_ci), min (length (l collate utf8_en_ci)) from t_28754;
select lower (substr (l collate utf8_en_ci, 895, 7)), count (*) from t_28754 group by l collate utf8_en_ci order by 1;

evaluate 'Case 10: a COLLATE cast of CHAR and of NULL';
select lower (c collate utf8_en_ci), count (*) from t_28754 group by c collate utf8_en_ci order by 1;
select count (*) from t_28754 where s collate utf8_en_ci is null;

evaluate 'Case 11: a COLLATE cast over a CAST, where the borrowed string is the result of the node below';
select count (*) from t_28754 where cast (mod (id, 3) as varchar (10)) collate utf8_en_ci = '1';
select lower (cast (s as char (8)) collate utf8_en_ci), count (*) from t_28754 group by cast (s as char (8)) collate utf8_en_ci order by 1;
select id, cast (id as varchar (10)) collate utf8_en_ci from t_28754 where id <= 12 order by cast (id as varchar (10)) collate utf8_en_ci, id;

drop table t_28754, u_28754;
