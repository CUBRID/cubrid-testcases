/**
 *  This test case verifies CBRD-29326: strings stored compressed that an UPDATE or a SELECT only writes again
 *
 *  A string of 255 bytes or more is stored compressed when that makes it smaller. An UPDATE writes the columns it does
 *  not assign in the form the old record has, and a block that only outputs a column writes it to its list file in
 *  that form too. Neither decompresses the string any more, so every reader of the characters must still get them.
 *
 *  The strings are compared with the values they are made from. A comparison of one row prints 1 for a right string,
 *  and the sum of the comparisons of many rows prints the number of right strings.
 *
 *  Coverage:
 *    Case 1:  the columns that an UPDATE does not assign, next to NULL, empty and short strings
 *    Case 2:  the same rows updated again, and an UPDATE that reads a column it does not assign
 *    Case 3:  indexes on the columns that are not assigned
 *    Case 4:  rows of an older representation, after columns were added and dropped
 *    Case 5:  rows that an UPDATE moves to another partition
 *    Case 6:  a trigger, ON DUPLICATE KEY UPDATE and MERGE
 *    Case 7:  plain output of the columns, by a sequential scan, an index scan and under ORDER BY, and of strings of
 *             several bytes a character
 *    Case 8:  output read by an outer block, a CTE, a set operator and CREATE TABLE AS
 *    Case 9:  output next to an expression, a filter, DISTINCT, GROUP BY, LIMIT and an analytic function on the column
 *    Case 10: a filter on compressed strings, with short and long values in turn
 */

drop table if exists t_str, t_part, t_copy, t_src, t_ko;
create table t_src (id int primary key, v varchar(3000), c varchar(300));
insert into t_src select rownum, repeat (concat ('row ', rownum, ' text '), 30 + mod (rownum, 50)), rpad (concat ('char ', rownum), 300, ' ') from db_class a, db_class b limit 200;
-- a trigger refers to the row, which a table that reuses OIDs does not allow
create table t_str (id int primary key, n int, v varchar(3000), c char(300), vn varchar(3000), s varchar(100)) dont_reuse_oid;
insert into t_str select id, 0, v, c, if (mod (id, 4) = 0, null, v), if (mod (id, 3) = 0, '', concat ('s', id)) from t_src;


evaluate 'Case 1: the strings that an UPDATE does not assign stay as they were';
update t_str set n = n + 1;
select count(*) as cnt, sum (n) as n, sum (t.v = s.v) as v_same, sum (t.c = s.c) as c_same, count (t.vn) as vn_cnt, sum (t.vn = s.v) as vn_same, sum (length (t.s)) as s_len from t_str t, t_src s where t.id = s.id;


evaluate 'Case 2: again, and with an assignment that reads a string';
update t_str set n = n + 1 where id <= 100;
update t_str set n = length (v) where id = 7;
update t_str set vn = concat (vn, '!') where id = 7;
select t.id, t.n - length (s.v) as diff, t.v = s.v as v_same, t.vn = concat (s.v, '!') as vn_same from t_str t, t_src s where t.id = s.id and t.id = 7;
select count(*) as cnt, sum (t.v = s.v) as v_same, sum (t.c = s.c) as c_same from t_str t, t_src s where t.id = s.id;


evaluate 'Case 3: the indexes on the strings find the updated rows';
create index i_v on t_str (v);
create index i_nc on t_str (n, c);
update t_str set n = 1000 + id;
select t.id from t_str t where t.v = (select v from t_src where id = 33) using index i_v(+);
select t.id from t_str t where t.n = 1044 and t.c = (select c from t_src where id = 44) using index i_nc(+);


evaluate 'Case 4: the rows of an older representation';
alter table t_str add column z varchar(2000) default 'dflt';
update t_str set n = n + 1 where mod (id, 2) = 0;
alter table t_str drop column s;
update t_str set n = n + 1;
select count(*) as cnt, sum (t.v = s.v) as v_same, sum (t.c = s.c) as c_same, sum (z = 'dflt') as z_same from t_str t, t_src s where t.id = s.id;


evaluate 'Case 5: the rows that move to another partition';
create table t_part (id int, k int, v varchar(3000), c char(300)) partition by range (k) (partition p0 values less than (100), partition p1 values less than maxvalue);
insert into t_part select id, id, v, c from t_src;
update t_part set k = k + 100 where id <= 50;
select if (k < 100, 'p0', 'p1') as p, count(*) as cnt, sum (t.v = s.v) as v_same, sum (t.c = s.c) as c_same from t_part t, t_src s where t.id = s.id group by if (k < 100, 'p0', 'p1') order by 1;


evaluate 'Case 6: a trigger, ON DUPLICATE KEY UPDATE and MERGE';
create trigger tr_str before update on t_str if new.id = 9 execute update t_part set k = -9 where id = obj.id;
update t_str set n = 5 where id = 9;
drop trigger tr_str;
insert into t_str (id, n) values (10, 0) on duplicate key update n = -10;
merge into t_str t using t_src s on (t.id = s.id and s.id between 11 and 13) when matched then update set t.n = -s.id;
select t.id, t.n, t.v = s.v as v_same, t.c = s.c as c_same from t_str t, t_src s where t.id = s.id and t.id between 9 and 13 order by t.id;
select t.k, t.v = s.v as v_same, t.c = s.c as c_same from t_part t, t_src s where t.id = s.id and t.id = 9;


evaluate 'Case 7: plain output of the strings';
select v from t_src where id = 1;
select id, v, c from t_src where id in (2, 3) order by id;
select v from t_src where id between 4 and 5 order by v desc;
select v from t_part where k = -9;
-- of several bytes a character, with a precision of just the characters that are stored
create table t_ko (id int primary key, v varchar(400) collate utf8_bin, c char(400) collate utf8_bin);
insert into t_ko values (1, repeat (_utf8'가나다라' collate utf8_bin, 100), repeat (_utf8'마바사아' collate utf8_bin, 100));
insert into t_ko values (2, repeat (_utf8'abcd' collate utf8_bin, 100), _utf8'가' collate utf8_bin);
select id, v from t_ko where id = 1;
select id, v from t_ko order by v;
select id, c from t_ko order by c;
update t_ko set id = id + 10;
select id, v, char_length (v) as v_len, char_length (c) as c_len from t_ko order by id;


evaluate 'Case 8: output read by other blocks';
select count(*) as cnt, sum (x.v = s.v) as v_same from (select id, v from t_str) x, t_src s where x.id = s.id;
with cte as (select id, v from t_str where id <= 20) select count(*) as cnt, sum (cte.v = s.v) as v_same, min (substring (cte.v, 1, 10)) as head from cte, t_src s where cte.id = s.id;
select count(*) as cnt from (select v from t_str union select v from t_src) x;
create table t_copy as select id, v, c from t_str;
select count(*) as cnt, sum (x.v = s.v) as v_same, sum (x.c = s.c) as c_same from t_copy x, t_src s where x.id = s.id;


evaluate 'Case 9: output next to a reader of the characters';
select id, length (v) as len, substring (v, 1, 12) as head from t_src where id < 4 order by id;
select v, upper (substring (v, 1, 5)) as up from t_src where id = 1;
select count(*) as cnt from (select distinct v from t_str) x;
select substring (v, 1, 8) as head, count(*) as cnt from (select v from t_str where id < 4 group by v) x group by substring (v, 1, 8) order by 1;
select substring (x.v, 1, 9) as head from (select v from t_str where id < 30 order by v limit 3) x order by 1;
select id, row_number () over (order by v) as rn from t_str where id < 5 order by id;


evaluate 'Case 10: a filter on strings, compressed in some rows and short in the others';
insert into t_copy select id + 1000, concat ('row ', id), 'short' from t_src;
insert into t_copy select id + 2000, v, c from t_src;
select count(*) as cnt from t_copy where v like 'row 7%';
select count(*) as cnt from t_copy where v in ('row 5', 'row 6') or c = 'char 8';
select id from t_copy where v = (select v from t_src where id = 21) order by id;
select count(*) as cnt, substring (max (v), 1, 7) as mx, min (v) as mn from t_copy where v <> 'none' and id > 1000;


drop table if exists t_str, t_part, t_copy, t_src, t_ko;
