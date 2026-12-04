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

drop table th_r, tr_r;
