/**
 *  This test case verifies CBRD-28110: with stale statistics, a range above the histogram was estimated at one row
 *  and a far less selective index was chosen
 *
 *  Rows added after the statistics to a column whose values grow lie past the upper end of its histogram, where a
 *  range over them was estimated at one row, so the index of the range won over the index of an equality that reads
 *  far fewer rows. When a range reaches past the upper end, the optimizer now asks for the rows the table holds and
 *  for the largest key of an index on the column, and counts the values between the upper end and that key at the
 *  density the histogram measured, at most as many as the rows added. A column whose added rows fall among the old
 *  values keeps its largest key, so a range past it keeps its estimate. The plans show the index each query reads,
 *  and the results do not change.
 *
 *  Coverage:
 *    Case 1: BETWEEN over days added after the statistics, with an equality on another index
 *    Case 2: BETWEEN over numbers added after the statistics
 *    Case 3: a range with only a lower bound, created >= a time added after the statistics
 *    Case 4: a range past every row and a range inside the histogram keep the index of the range
 *    Case 5: a column of random values whose added rows fall among the old values: a range past its largest value
 *            holds no row and keeps the index of that column
 *    Case 6: once the statistics count every row, the range of Case 1 is priced inside the histogram
 *    Case 7: a string column under a binary collation, order numbers and times written as digits, added after
 *            the statistics
 *    Case 8: a column of few values, 50 rows a day: its histogram holds only most common values, and the scale is
 *            measured from them
 *    Case 9: one row far above every other (9999-12-31) does not hide the rows added just above the histogram
 */

drop table if exists th_r, tr_r;
create table th_r (id int not null primary key, created datetime not null, ord_no int not null, st int not null, amount int not null);
create index idx_th_r_created on th_r (created);
create index idx_th_r_ord on th_r (ord_no);
create index idx_th_r_st on th_r (st);

-- one row a minute from 2024-01-01 00:01 to 2024-01-07 22:40 with ord_no 1000001 to 1010000, then their statistics
insert into th_r
  select rownum, datetime'2024-01-01 00:00:00' + rownum * 60000, 1000000 + rownum, mod (rownum * 7919, 200) + 1, mod (rownum * 104729, 100000) + 1
  from db_attribute a, db_attribute b, db_class c limit 10000;
update statistics on th_r with fullscan;
-- added after the statistics: the same pattern up to 2024-03-10 10:40 and ord_no 1100000
insert into th_r
  select 10000 + rownum, datetime'2024-01-01 00:00:00' + (10000 + rownum) * 60000, 1010000 + rownum, mod ((10000 + rownum) * 7919, 200) + 1, mod ((10000 + rownum) * 104729, 100000) + 1
  from db_attribute a, db_attribute b, db_class c limit 90000;

-- random prices 1 to 10000: 10000 rows, their statistics, then 90000 rows more among the same prices
create table tr_r (id int not null primary key, price int not null, st int not null);
create index idx_tr_r_price on tr_r (price);
create index idx_tr_r_st on tr_r (st);
insert into tr_r
  select rownum, mod (rownum * 104729, 10000) + 1, mod (rownum * 7919, 200) + 1
  from db_attribute a, db_attribute b, db_class c limit 10000;
update statistics on tr_r with fullscan;
insert into tr_r
  select 10000 + rownum, mod ((10000 + rownum) * 104729, 10000) + 1, mod ((10000 + rownum) * 7919, 200) + 1
  from db_attribute a, db_attribute b, db_class c limit 90000;

evaluate 'Case 1: BETWEEN over days added after the statistics reads the index of st; result = 72 rows';
--@queryplan
select /*+ recompile */ count (*), sum (amount) from th_r where created between datetime'2024-02-01 00:00:00' and datetime'2024-02-10 23:59:59' and st = 17;

evaluate 'Case 2: BETWEEN over numbers added after the statistics reads the index of st; result = 75 rows';
--@queryplan
select /*+ recompile */ count (*), sum (amount) from th_r where ord_no between 1050001 and 1065000 and st = 17;

evaluate 'Case 3: created >= a time added after the statistics reads the index of st; result = 277 rows';
--@queryplan
select /*+ recompile */ count (*), sum (amount) from th_r where created >= datetime'2024-02-01 00:00:00' and st = 17;

evaluate 'Case 4: a range past every row and a range inside the histogram read the index of created; result = 0 rows twice';
--@queryplan
select /*+ recompile */ count (*), sum (amount) from th_r where created between datetime'2027-01-01 00:00:00' and datetime'2027-01-02 00:00:00' and st = 17;
--@queryplan
select /*+ recompile */ count (*), sum (amount) from th_r where created between datetime'2024-01-03 00:00:00' and datetime'2024-01-03 01:00:00' and st = 17;

evaluate 'Case 5: random prices, a range past the largest one reads the index of price; result = 0 rows twice';
--@queryplan
select /*+ recompile */ sum (st) from tr_r where price > 10000;
--@queryplan
select /*+ recompile */ count (*) from tr_r where price between 10001 and 12000 and st = 17;

evaluate 'Case 6: with statistics of every row, the range of Case 1 reads the index of st; result = 72 rows';
update statistics on th_r with fullscan;
--@queryplan
select /*+ recompile */ count (*), sum (amount) from th_r where created between datetime'2024-02-01 00:00:00' and datetime'2024-02-10 23:59:59' and st = 17;

-- strings that grow: an order number and a time written as digits under a binary collation. 10000 rows, one every ten minutes from 2024-01-01 00:10 to 2024-03-10 10:40,
-- their statistics, then 90000 more (up to 2025-11-25)
drop table if exists ts_r;
create table ts_r (id int not null primary key, ord varchar(12) collate utf8_bin not null, ymd varchar(12) collate utf8_bin not null, st int not null);
create index idx_ts_r_ord on ts_r (ord);
create index idx_ts_r_ymd on ts_r (ymd);
create index idx_ts_r_st on ts_r (st);
insert into ts_r
  select rownum, 'ORD-' || lpad (rownum, 7, '0'), to_char (datetime'2024-01-01 00:00:00' + rownum * 600000, 'YYYYMMDDHH24MI'), mod (rownum * 7919, 200) + 1
  from db_attribute a, db_attribute b, db_class c limit 10000;
update statistics on ts_r with fullscan;
insert into ts_r
  select 10000 + rownum, 'ORD-' || lpad (10000 + rownum, 7, '0'), to_char (datetime'2024-01-01 00:00:00' + (10000 + rownum) * 600000, 'YYYYMMDDHH24MI'), mod ((10000 + rownum) * 7919, 200) + 1
  from db_attribute a, db_attribute b, db_class c limit 90000;

evaluate 'Case 7: ranges over order numbers and times added after the statistics read the index of st; result = 75, 250 and 236 rows';
--@queryplan
select /*+ recompile */ count (*) from ts_r where ord between 'ORD-0050001' and 'ORD-0065000' and st = 17;
--@queryplan
select /*+ recompile */ count (*) from ts_r where ord > 'ORD-0050000' and st = 17;
--@queryplan
select /*+ recompile */ count (*) from ts_r where ymd >= '202501010000' and st = 17;

-- 50 rows a day: 200 days in the statistics, every one of them a most common value, then 1800 days more
drop table if exists td_r;
create table td_r (id int not null primary key, d date not null, st int not null);
create index idx_td_r_d on td_r (d);
create index idx_td_r_st on td_r (st);
insert into td_r
  select rownum, date'2024-01-01' + cast ((rownum - 1) / 50 as int), mod (rownum * 7919, 200) + 1
  from db_attribute a, db_attribute b, db_class c limit 10000;
update statistics on td_r with fullscan;
insert into td_r
  select 10000 + rownum, date'2024-01-01' + cast ((10000 + rownum - 1) / 50 as int), mod ((10000 + rownum) * 7919, 200) + 1
  from db_attribute a, db_attribute b, db_class c limit 90000;

evaluate 'Case 8: a range over days added after the statistics, 50 rows a day, reads the index of st; result = 279 rows';
--@queryplan
select /*+ recompile */ count (*) from td_r where d >= date'2026-06-01' and st = 17;

-- the rows of th_r, one a minute, and one row of 9999-12-31 added after the statistics
drop table if exists tn_r;
create table tn_r (id int not null primary key, created datetime not null, st int not null);
create index idx_tn_r_created on tn_r (created);
create index idx_tn_r_st on tn_r (st);
insert into tn_r
  select rownum, datetime'2024-01-01 00:00:00' + rownum * 60000, mod (rownum * 7919, 200) + 1
  from db_attribute a, db_attribute b, db_class c limit 10000;
update statistics on tn_r with fullscan;
insert into tn_r
  select 10000 + rownum, datetime'2024-01-01 00:00:00' + (10000 + rownum) * 60000, mod ((10000 + rownum) * 7919, 200) + 1
  from db_attribute a, db_attribute b, db_class c limit 90000;
insert into tn_r values (200000, datetime'9999-12-31 00:00:00', 1);

evaluate 'Case 9: with one row of 9999-12-31, BETWEEN over days added after the statistics reads the index of st; result = 72 rows';
--@queryplan
select /*+ recompile */ count (*) from tn_r where created between datetime'2024-02-01 00:00:00' and datetime'2024-02-10 23:59:59' and st = 17;

drop table th_r, tr_r, ts_r, td_r, tn_r;
