/**
 *  This test case verifies CBRD-29194: index skip scan over more than one leading column, within a range of the first column, and on mixed direction indexes
 *
 *  An index skip scan skips all the leading columns before the first column with a term, and with a constant range
 *  term on the first column it skips only the values within the range. On an index of mixed directions, an index
 *  skip scan that reads a key list and skips the ORDER BY or GROUP BY sort reads the list in the order of the index
 *  column and the scan. Each query is shown with its trace and followed by its NO_INDEX_SS twin.
 *
 *  Coverage:
 *    Case 1:  index (a desc, b, id) - key list with ORDER BY a, b desc, id desc and the sort skipped
 *    Case 2:  index (a desc, b, id) - key list with ORDER BY desc and GROUP BY, the sort skipped
 *    Case 3:  index (a, b, c) - a term on c skips a and b, with nulls in a and b
 *    Case 4:  index (a desc, b, c desc) - a term on c skips a and b, ORDER BY a desc, b and descending
 *    Case 5:  index (a, b, c, d) - a term on d skips a, b and c, and a key list on c skips a and b
 *    Case 6:  index (a, b, c) - a range on a and a term on b skip the values of a within the range
 *    Case 7:  index (a desc, b, c) - one sided and reversed ranges on a, with nulls in a
 *    Case 8:  index (s, b) on char(6) - a range on s with trailing spaces
 */
drop table if exists t_mix, t_k, t_kd, t_k3, t_r, t_rd, t_ch;

create table t_mix (id int primary key, a int, b int, c int);
insert into t_mix select rownum, mod(rownum, 5), mod(rownum * 7, 100), rownum from db_class x1, db_class x2 limit 2000;
create index i_mix on t_mix (a desc, b, id);

-- t_k: a and b have nulls; c = 7 is in some groups of (a, b) only
create table t_k (id int primary key, a int, b int, c int);
insert into t_k select rownum, case when mod(rownum, 31) = 0 then null else mod(rownum, 4) end,
  case when mod(rownum, 37) = 0 then null else mod(rownum, 3) end, mod(rownum, 50)
  from db_class x1, db_class x2 limit 3000;
create index i_k on t_k (a, b, c);
create table t_kd as select * from t_k;
create index i_kd on t_kd (a desc, b, c desc);

create table t_k3 (id int primary key, a int, b int, c int, d int);
insert into t_k3 select rownum, mod(rownum, 3), mod(rownum, 2), mod(rownum, 5), mod(rownum, 40) from db_class x1, db_class x2 limit 3000;
create index i_k3 on t_k3 (a, b, c, d);

-- t_r: 20 values of a, nulls in a
create table t_r (id int primary key, a int, b int, c int);
insert into t_r select rownum, case when mod(rownum, 41) = 0 then null else mod(rownum, 20) end, mod(rownum * 7, 30), rownum
  from db_class x1, db_class x2 limit 3000;
create index i_r on t_r (a, b, c);
create table t_rd as select * from t_r;
create index i_rd on t_rd (a desc, b, c);

create table t_ch (id int primary key, s char(6), b int);
insert into t_ch select rownum, case mod(rownum, 6) when 0 then 'ab' when 1 then 'ab ' when 2 then 'ac' when 3 then 'b' when 4 then 'abc' else null end, mod(rownum, 10)
  from db_class x1, db_class x2 limit 3000;
create index i_ch on t_ch (s, b);

update statistics on t_mix, t_k, t_kd, t_k3, t_r, t_rd, t_ch with fullscan;

set trace on;

evaluate 'Case 1: index (a desc, b, id) - key list with ORDER BY a, b desc, id desc and the sort skipped';
select /*+ INDEX_SS */ a, b, id from t_mix where b in (7, 97) order by a, b desc, id desc limit 12;
show trace;
select /*+ NO_INDEX_SS */ a, b, id from t_mix where b in (7, 97) order by a, b desc, id desc limit 12;

evaluate 'Case 2: index (a desc, b, id) - key list with ORDER BY desc and GROUP BY, the sort skipped';
select /*+ INDEX_SS */ a, b, id from t_mix where b in (14, 7, 97) order by a desc, b, id limit 12;
show trace;
select /*+ NO_INDEX_SS */ a, b, id from t_mix where b in (14, 7, 97) order by a desc, b, id limit 12;
select /*+ INDEX_SS */ a, b, count(*) from t_mix where b in (7, 97) group by a, b desc;
show trace;
select /*+ NO_INDEX_SS */ a, b, count(*) from t_mix where b in (7, 97) group by a, b desc;

evaluate 'Case 3: index (a, b, c) - a term on c skips a and b, with nulls in a and b';
select /*+ INDEX_SS */ a, b, c, count(*) from t_k where c = 7 group by a, b, c order by a, b;
show trace;
select /*+ NO_INDEX_SS */ a, b, c, count(*) from t_k where c = 7 group by a, b, c order by a, b;
select /*+ INDEX_SS */ count(*), sum(id) from t_k where c between 10 and 12;
show trace;
select /*+ NO_INDEX_SS */ count(*), sum(id) from t_k where c between 10 and 12;

evaluate 'Case 4: index (a desc, b, c desc) - a term on c skips a and b, ORDER BY a desc, b and descending';
select /*+ INDEX_SS */ a, b, c, count(*) from t_kd where c = 7 group by a, b, c order by a desc, b, c desc;
show trace;
select /*+ NO_INDEX_SS */ a, b, c, count(*) from t_kd where c = 7 group by a, b, c order by a desc, b, c desc;
select /*+ INDEX_SS */ a, b, c from t_kd where c in (7, 8) order by a, b desc, c limit 10;
show trace;
select /*+ NO_INDEX_SS */ a, b, c from t_kd where c in (7, 8) order by a, b desc, c limit 10;

evaluate 'Case 5: index (a, b, c, d) - a term on d skips a, b and c, and a key list on c skips a and b';
select /*+ INDEX_SS */ count(*), sum(id) from t_k3 where d = 13;
show trace;
select /*+ NO_INDEX_SS */ count(*), sum(id) from t_k3 where d = 13;
select /*+ INDEX_SS */ a, b, c, count(*) from t_k3 where c in (1, 3) and d < 3 group by a, b, c;
show trace;
select /*+ NO_INDEX_SS */ a, b, c, count(*) from t_k3 where c in (1, 3) and d < 3 group by a, b, c;

evaluate 'Case 6: index (a, b, c) - a range on a and a term on b skip the values of a within the range';
select /*+ INDEX_SS */ a, count(*), sum(c) from t_r where a between 3 and 6 and b = 7 group by a;
show trace;
select /*+ NO_INDEX_SS */ a, count(*), sum(c) from t_r where a between 3 and 6 and b = 7 group by a;
select /*+ INDEX_SS */ a, b, c from t_r where a > 2.5 and a <= 4 and b = 7 order by a, b, c;
show trace;
select /*+ NO_INDEX_SS */ a, b, c from t_r where a > 2.5 and a <= 4 and b = 7 order by a, b, c;

evaluate 'Case 7: index (a desc, b, c) - one sided and reversed ranges on a, with nulls in a';
select /*+ INDEX_SS */ a, count(*) from t_rd where a >= 17 and b = 7 group by a order by a desc;
show trace;
select /*+ NO_INDEX_SS */ a, count(*) from t_rd where a >= 17 and b = 7 group by a order by a desc;
select /*+ INDEX_SS */ a, count(*) from t_rd where a < 2 and b = 7 group by a;
show trace;
select /*+ NO_INDEX_SS */ a, count(*) from t_rd where a < 2 and b = 7 group by a;
select /*+ INDEX_SS */ count(*) from t_rd where a between 7 and 3 and b = 7;
show trace;
select /*+ NO_INDEX_SS */ count(*) from t_rd where a between 7 and 3 and b = 7;

evaluate 'Case 8: index (s, b) on char(6) - a range on s with trailing spaces';
select /*+ INDEX_SS */ s, count(*) from t_ch where s between 'ab ' and 'ac' and b = 3 group by s;
show trace;
select /*+ NO_INDEX_SS */ s, count(*) from t_ch where s between 'ab ' and 'ac' and b = 3 group by s;
select /*+ INDEX_SS */ s, count(*) from t_ch where s > 'ab' and b = 3 group by s;
show trace;
select /*+ NO_INDEX_SS */ s, count(*) from t_ch where s > 'ab' and b = 3 group by s;

set trace off;
drop table t_mix, t_k, t_kd, t_k3, t_r, t_rd, t_ch;
