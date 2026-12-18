/**
 *  This test case verifies CBRD-29129: Build histograms without copying the sampled strings,
 *  so UPDATE STATISTICS on wide string columns uses less memory
 *
 *  The sampled values are now moved, not copied, from the sample to the list of distinct values, to
 *  the MCV list and the bucket endpoints. A value read after it was moved out would leave an empty
 *  or a wrong value in the histogram, so the cases look the values of each column up in the stored
 *  histogram. The histograms themselves do not change, and the memory is not checked here.
 *
 *  Coverage:
 *    Case 1:  duplicated values: every distinct value is in the histogram as an MCV or an endpoint
 *    Case 2:  all values distinct: every value is in the histogram
 *    Case 3:  more distinct values than MCVs and buckets: the last endpoint is the largest value
 *    Case 4:  the same checks on a partitioned table
 *    Case 5:  a second UPDATE STATISTICS builds the same histograms
 */

-- 400 distinct values fit in the 300 MCVs and 300 buckets of a histogram, so none of them is merged into the bucket
-- of another value. The 4,000 rows of t_dup hold each value 10 times, the 400 rows of t_uni hold each value once, and
-- the 3,000 distinct values of t_many do not fit. Every sample holds all rows: its smallest size is 10,000 rows.
-- The strings are longer than the 15 bytes that a std::string keeps in itself, so that a move empties the source, and
-- short so that 400 of them are looked up in a histogram quickly.
drop table if exists t_dup, t_uni, t_many, t_part;
drop table if exists t_hist;

create table t_dup (id int, k int, s varchar(4000), c char(20), vb bit varying(2000));
insert into t_dup
  select rownum, mod(rownum, 400), md5(mod(rownum, 400)), 'c' || mod(rownum, 400) || '_end',
         cast(md5(mod(rownum, 400)) as bit varying(2000))
  from db_class a, db_class b, db_class c limit 4000;

create table t_uni (id int, k int, s varchar(4000), c char(20), vb bit varying(2000));
insert into t_uni select * from t_dup where id <= 400;

create table t_many (id int, k int, s varchar(4000), c char(20), vb bit varying(2000));
insert into t_many
  select rownum, rownum, md5(rownum), 'c' || rownum || '_end', cast(md5(rownum) as bit varying(2000))
  from db_class a, db_class b, db_class c limit 3000;

create table t_part (id int, k int, s varchar(4000), c char(20), vb bit varying(2000)) partition by hash (id) partitions 4;
insert into t_part select * from t_dup;

update statistics on t_dup, t_uni, t_many, t_part;

-- the histograms in hexadecimal, kept for the cases below and for the comparison of Case 5
create table t_hist as
  select c.class_name as tbl, h.key_attr as col, hex(h.histogram_values) as b
  from _db_histogram h, _db_class c
  where h.class_of = c.class_of and c.class_name in ('t_dup', 't_uni', 't_many', 't_part');


evaluate 'Case 1: duplicated values - every distinct value is an MCV or an endpoint; result = 400 for each column';
select x.col, count(*) as found_cnt
from (select distinct 'k' as col, lpad(conv(k, 10, 16), 16, '0') as v from t_dup
      union all select distinct 's', hex(s) from t_dup
      union all select distinct 'c', hex(rtrim(c)) from t_dup
      union all select distinct 'vb', hex(vb) from t_dup) x,
     t_hist y
where y.tbl = 't_dup' and x.col = y.col and position(x.v in y.b) > 0
group by x.col
order by x.col;


evaluate 'Case 2: all values distinct - every value is an MCV or an endpoint; result = 400 for each column';
select x.col, count(*) as found_cnt
from (select 'k' as col, lpad(conv(k, 10, 16), 16, '0') as v from t_uni
      union all select 's', hex(s) from t_uni
      union all select 'c', hex(rtrim(c)) from t_uni
      union all select 'vb', hex(vb) from t_uni) x,
     t_hist y
where y.tbl = 't_uni' and x.col = y.col and position(x.v in y.b) > 0
group by x.col
order by x.col;


-- the strings of a histogram follow its fixed-size records, the endpoint of the last bucket last, so the tail of the
-- histogram as long as the largest value is the last endpoint
evaluate 'Case 3: more distinct values than MCVs and buckets - the last endpoint is the largest value; result = the same value in both columns';
select x.col, x.v as max_value, right(y.b, char_length(x.v)) as last_endpoint
from (select 's' as col, hex(max(s)) as v from t_many
      union all select 'c', hex(rtrim(max(c))) from t_many
      union all select 'vb', hex(max(vb)) from t_many) x,
     t_hist y
where y.tbl = 't_many' and x.col = y.col
order by x.col;


evaluate 'Case 4: partitioned table - every distinct value is an MCV or an endpoint; result = 400 for each column';
select x.col, count(*) as found_cnt
from (select distinct 'k' as col, lpad(conv(k, 10, 16), 16, '0') as v from t_part
      union all select distinct 's', hex(s) from t_part
      union all select distinct 'c', hex(rtrim(c)) from t_part
      union all select distinct 'vb', hex(vb) from t_part) x,
     t_hist y
where y.tbl = 't_part' and x.col = y.col and position(x.v in y.b) > 0
group by x.col
order by x.col;


evaluate 'Case 5: a second UPDATE STATISTICS builds the same histograms; result = 20 columns, 0 of them changed';
update statistics on t_dup, t_uni, t_many, t_part;
select count(*) as col_cnt, sum(if (s.b = hex(h.histogram_values), 0, 1)) as changed
from t_hist s, _db_histogram h, _db_class c
where h.class_of = c.class_of and c.class_name = s.tbl and h.key_attr = s.col;

drop table t_dup, t_uni, t_many, t_part;
drop table t_hist;
