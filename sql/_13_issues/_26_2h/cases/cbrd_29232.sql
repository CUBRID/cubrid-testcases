/**
 *  This test case verifies CBRD-29232: a bitmap heap scan is not chosen over a faster sequential scan for an
 *  equality matching 30 % of the rows
 *
 *  The bitmap heap scan of an index scan (CBRD-28032) is priced as the scan in key order less what the bitmap saves,
 *  and the rows of both are priced for the choice among the index scans of a node, well under what a row of a
 *  sequential scan costs next to them. With equal page prices the bitmap heap scan then undercut the sequential scan
 *  on its rows alone: an equality matching 30 % of the table, whose rows lie on every heap page, chose the bitmap
 *  heap scan and ran about 5 times longer than the sequential scan. The fix makes the bitmap heap scan only where
 *  the scan in key order it replaces is priced below the sequential scan, or where it beats the sequential scan with
 *  its rows at their measured price. Each case prints the plan; the guards keep the bitmap heap scan where the scan
 *  in key order is not put below the sequential scan.
 *
 *  Coverage:
 *    Case 1:  the aggregate derived table of the issue, an equality matching 30 % of the rows - sequential scan
 *    Case 2:  the GROUP BY of the issue fed by the same equality - sequential scan
 *    Case 3:  an equality matching 40 % of the rows - sequential scan
 *    Case 4:  guard - an equality matching 20 % of the rows, where the scan in key order is not put below the
 *             sequential scan, keeps the bitmap heap scan
 *    Case 5:  the driving scan of a join, an equality matching 30 % of the rows - sequential scan
 *    Case 6:  guard - a range matching 1 % of the rows keeps the bitmap heap scan
 *    Case 7:  guard - a range matching 5 % of the rows keeps the bitmap heap scan
 *    Case 8:  guard - a range on the primary key matching 1 % of the rows keeps the bitmap heap scan
 *    Case 9:  the results of the equality through the sequential scan and through the index are the same
 */
drop table if exists t_ord, t_cust;

-- 200,000 rows: status takes 4 values, open 30 %, closed 40 %, pending 20 %, cancel 10 %, spread over every page,
-- cid takes 50,000 values, 4 rows each
create table t_ord (oid int primary key, cid int not null, amount numeric(12,2) not null, status varchar(10) not null, odate date not null);
insert into t_ord
  select rownum, mod(rownum * 7919, 50000) + 1, cast((mod(rownum * 104729, 999800) + 100) / 100.0 as numeric(12,2)),
         case when mod(rownum * 7907, 10) < 3 then 'open' when mod(rownum * 7907, 10) < 7 then 'closed'
              when mod(rownum * 7907, 10) < 9 then 'pending' else 'cancel' end,
         date'2020-01-01' + mod(rownum * 31, 1826)
  from db_attribute a, db_attribute b, db_class c limit 200000;
create index i_ord_cid on t_ord (cid);
create index i_ord_status on t_ord (status);
create table t_cust (cid int primary key, region int);
insert into t_cust select rownum, mod(rownum, 10) from db_attribute a, db_attribute b limit 50000;
update statistics on t_ord, t_cust with fullscan;

evaluate 'Case 1: the aggregate derived table of the issue, an equality matching 30 % of the rows - sequential scan';
--@queryplan
select d.total_amount from (select sum(amount) as total_amount, max(cid) as max_cid from t_ord where status = 'open') d where d.max_cid = 50000;

evaluate 'Case 2: the GROUP BY of the issue fed by the same equality - sequential scan';
--@queryplan
select cid, sum(amount) from t_ord where status = 'open' group by cid having sum(amount) > 25000 order by cid limit 5;

evaluate 'Case 3: an equality matching 40 % of the rows - sequential scan';
--@queryplan
select sum(amount), max(cid), count(*) from t_ord where status = 'closed';

evaluate 'Case 4: guard - an equality matching 20 % of the rows keeps the bitmap heap scan';
--@queryplan
select count(*), min(odate), max(odate) from t_ord where status = 'pending';

evaluate 'Case 5: the driving scan of a join, an equality matching 30 % of the rows - sequential scan';
--@queryplan
select c.region, count(*) from t_ord o, t_cust c where o.status = 'open' and c.cid = o.cid group by c.region;

evaluate 'Case 6: guard - a range matching 1 % of the rows keeps the bitmap heap scan';
--@queryplan
select sum(amount), max(cid), count(*) from t_ord where cid <= 500;

evaluate 'Case 7: guard - a range matching 5 % of the rows keeps the bitmap heap scan';
--@queryplan
select count(*), min(amount), max(amount) from t_ord where cid <= 2500;

evaluate 'Case 8: guard - a range on the primary key matching 1 % of the rows keeps the bitmap heap scan';
--@queryplan
select count(*), sum(cid) from t_ord where oid <= 2000;

evaluate 'Case 9: the results of the equality through the sequential scan and through the index are the same';
select sum(amount), max(cid), count(*) from t_ord where status = 'open';
select sum(amount), max(cid), count(*) from t_ord where status = 'open' using index none;
select sum(amount), max(cid), count(*) from t_ord where status = 'open' using index i_ord_status;

drop table t_ord, t_cust;
