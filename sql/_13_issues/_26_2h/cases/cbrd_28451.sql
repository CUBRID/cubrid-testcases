/**
 *  This test case verifies CBRD-28451: a DESC function index on a partitioned table returns no rows for a condition such as abs(a) = 3
 *
 *  When a function index such as (abs(a) desc, b) was created on a partitioned
 *  table, the index of each partition was built again from the function
 *  expression and lost the DESC direction of the function key. The partitions
 *  then held ASC keys under a DESC parent index, and an index scan through the
 *  parent read the partition keys in the wrong order - abs(a) = 3 and
 *  abs(a) >= 3 returned no rows, and an index scan as the inner side of a
 *  nested loop join failed on the domain check. The same recreation turned the
 *  function key of a renamed, copied (LIKE) or changed (ALTER CHANGE) table to
 *  ASC. A partition added later (ADD PARTITION, REORGANIZE PARTITION, a late
 *  PARTITION BY) also took the direction of the key column before each column
 *  that follows the function key, and lost a column name when the function
 *  reads two or more columns, so an INSERT into such a partition failed.
 *  The fix keeps the direction of the function key in the recreated index, and
 *  a new partition copies the column names and directions of the parent index.
 *
 *  Each query that reads through the index is followed by its twin, which reads
 *  the table pn without an index - pn holds the same rows and is not
 *  partitioned. Both print count, sum, min and max of id, or the ids of an
 *  ordered top 30 in their order. The parallel scan of Case 9 is also followed
 *  by its serial twin, and its trace shows the parallel workers line. The
 *  catalog checks print the rows of db_index_key.
 *
 *  Coverage:
 *    Case 1:  the Jira query, =, >=, between, < and an ordered top 30
 *    Case 2:  a one column index (abs(a) desc)
 *    Case 3:  ADD PARTITION and REORGANIZE PARTITION after the index, with the
 *             function key first and in the middle of the index
 *    Case 4:  PARTITION BY on a table that already has the index
 *    Case 5:  RENAME, CREATE TABLE LIKE and ALTER CHANGE keep the DESC function key
 *    Case 6:  an index on a function of two columns, ADD PARTITION and INSERT
 *    Case 7:  the partitioned table as the inner side of a nested loop join
 *    Case 8:  every partition index has the column names and directions of its parent index
 *    Case 9:  a parallel index scan of the partitioned table returns the rows of the
 *             serial scan and of the table without the index
 *    Case 10: OWNER TO, PROMOTE PARTITION and ALTER MODIFY keep the DESC function key
 */
drop table if exists pn, pp, ps, pg, plate, prn0, prn, pch, nrn0, nrn, nch, plike, pg2, drv, bn, bp, ppr, ppr__p__p0, pmd;
create table pn (id int primary key, a int, b int);
insert into pn select level, mod(level, 11) - 5, mod(level, 50) from db_root connect by level <= 3000;
create table drv (v int);
insert into drv values (0), (1), (2), (3), (4), (5), (6);

evaluate 'Case 1: the Jira query on a partitioned table returns the rows of the table without the index';
create table pp (id int primary key, a int, b int) partition by range (id) (partition p0 values less than (1000), partition p1 values less than (2000), partition p2 values less than maxvalue);
insert into pp select * from pn;
create index i_d on pp (abs(a) desc, b);
--@queryplan
select count(*), sum(id), min(id), max(id) from pp where abs(a) = 3 using index i_d(+);
select count(*), sum(id), min(id), max(id) from pn where abs(a) = 3 using index none;
select count(*), sum(id), min(id), max(id) from pp where abs(a) >= 3 using index i_d(+);
select count(*), sum(id), min(id), max(id) from pn where abs(a) >= 3 using index none;
select count(*), sum(id), min(id), max(id) from pp where abs(a) between 2 and 3 and b > 10 using index i_d(+);
select count(*), sum(id), min(id), max(id) from pn where abs(a) between 2 and 3 and b > 10 using index none;
select count(*), sum(id), min(id), max(id) from pp where abs(a) < 3 using index i_d(+);
select count(*), sum(id), min(id), max(id) from pn where abs(a) < 3 using index none;
select count(*), group_concat(lpad(rn, 2, '0') || ':' || id order by 1 separator ' ') from (select rownum rn, t.id from (select id from pp where abs(a) >= 3 using index i_d(+) order by abs(a) desc, b, id limit 30) t) x;
select count(*), group_concat(lpad(rn, 2, '0') || ':' || id order by 1 separator ' ') from (select rownum rn, t.id from (select id from pn where abs(a) >= 3 using index none order by abs(a) desc, b, id limit 30) t) x;

evaluate 'Case 2: a one column DESC function index returns the rows of the table without the index';
create table ps (id int primary key, a int, b int) partition by range (id) (partition p0 values less than (1000), partition p1 values less than maxvalue);
insert into ps select * from pn;
create index i_s on ps (abs(a) desc);
select count(*), sum(id), min(id), max(id) from ps where abs(a) = 3 using index i_s(+);
select count(*), sum(id), min(id), max(id) from pn where abs(a) = 3 using index none;
select count(*), sum(id), min(id), max(id) from ps where abs(a) >= 3 using index i_s(+);
select count(*), sum(id), min(id), max(id) from pn where abs(a) >= 3 using index none;

evaluate 'Case 3: after ADD PARTITION and REORGANIZE PARTITION the index returns the rows of the table without the index';
create table pg (id int primary key, a int, b int) partition by range (id) (partition p0 values less than (1000), partition p1 values less than (2000));
insert into pg select * from pn where id < 2000;
create index i_g on pg (abs(a) desc, b);
create index i_g3 on pg (b, abs(a) desc, id);
alter table pg add partition (partition p2 values less than (2500), partition p3 values less than maxvalue);
insert into pg select * from pn where id >= 2000;
alter table pg reorganize partition p0 into (partition p0a values less than (500), partition p0b values less than (1000));
--@queryplan
select count(*), sum(id), min(id), max(id) from pg where abs(a) = 3 using index i_g(+);
select count(*), sum(id), min(id), max(id) from pn where abs(a) = 3 using index none;
select count(*), sum(id), min(id), max(id) from pg where abs(a) >= 3 using index i_g(+);
select count(*), sum(id), min(id), max(id) from pn where abs(a) >= 3 using index none;
select count(*), sum(id), min(id), max(id) from pg where abs(a) = 3 and b > 10 using index i_g(+);
select count(*), sum(id), min(id), max(id) from pn where abs(a) = 3 and b > 10 using index none;
select count(*), sum(id), min(id), max(id) from pg where b = 7 and abs(a) = 3 and id > 100 using index i_g3(+);
select count(*), sum(id), min(id), max(id) from pn where b = 7 and abs(a) = 3 and id > 100 using index none;

evaluate 'Case 4: after PARTITION BY on a table with the index the index returns the rows of the table without the index';
create table plate (id int primary key, a int, b int);
insert into plate select * from pn;
create index i_lt on plate (abs(a) desc, b);
alter table plate partition by range (id) (partition p0 values less than (1000), partition p1 values less than (2000), partition p2 values less than maxvalue);
--@queryplan
select count(*), sum(id), min(id), max(id) from plate where abs(a) >= 3 using index i_lt(+);
select count(*), sum(id), min(id), max(id) from pn where abs(a) >= 3 using index none;
select count(*), sum(id), min(id), max(id) from plate where abs(a) = 3 and b between 5 and 20 using index i_lt(+);
select count(*), sum(id), min(id), max(id) from pn where abs(a) = 3 and b between 5 and 20 using index none;

evaluate 'Case 5: RENAME, CREATE TABLE LIKE and ALTER CHANGE keep the DESC function key';
create table prn0 (id int primary key, a int, b int) partition by range (id) (partition p0 values less than (1000), partition p1 values less than maxvalue);
insert into prn0 select * from pn;
create index i_rn on prn0 (abs(a) desc, b);
rename table prn0 as prn;
create table pch (id int primary key, a int, b int) partition by range (id) (partition p0 values less than (1000), partition p1 values less than maxvalue);
insert into pch select * from pn;
create index i_ch on pch (abs(a) desc, b);
alter table pch change a a bigint;
create table nrn0 (id int primary key, a int, b int);
insert into nrn0 select * from pn;
create index i_nr on nrn0 (abs(a) desc, b);
rename table nrn0 as nrn;
create table nch (id int primary key, a int, b int);
insert into nch select * from pn;
create index i_nc on nch (abs(a) desc, b);
alter table nch change a a bigint;
create table plike like nch;
insert into plike select * from pn;
select class_name, index_name, key_order, asc_desc, key_attr_name from db_index_key where class_name in ('prn', 'pch', 'nrn', 'nch', 'plike') and index_name not like 'pk%' order by class_name, index_name, key_order;
select count(*), sum(id), min(id), max(id) from prn where abs(a) >= 3 and b < 30 using index i_rn(+);
select count(*), sum(id), min(id), max(id) from pn where abs(a) >= 3 and b < 30 using index none;
select count(*), sum(id), min(id), max(id) from pch where abs(a) >= 3 and b < 30 using index i_ch(+);
select count(*), sum(id), min(id), max(id) from pn where abs(a) >= 3 and b < 30 using index none;
select count(*), group_concat(lpad(rn, 2, '0') || ':' || v || ':' || b order by 1 separator ' ') from (select rownum rn, t.* from (select abs(a) v, b from nrn where abs(a) >= 3 using index i_nr(+) order by abs(a) desc, b limit 30) t) x;
select count(*), group_concat(lpad(rn, 2, '0') || ':' || v || ':' || b order by 1 separator ' ') from (select rownum rn, t.* from (select abs(a) v, b from pn where abs(a) >= 3 using index none order by abs(a) desc, b limit 30) t) x;

evaluate 'Case 6: an index on a function of two columns takes an INSERT into a partition added after it';
create table pg2 (id int primary key, a int, b int) partition by range (id) (partition p0 values less than (1000), partition p1 values less than (2000));
insert into pg2 select * from pn where id < 2000;
create index i_g2 on pg2 (mod(a, b) desc, id);
alter table pg2 add partition (partition p2 values less than maxvalue);
insert into pg2 select * from pn where id >= 2000;
select count(*), sum(id), min(id), max(id) from pg2;
select count(*), sum(id), min(id), max(id) from pg2 where mod(a, b) >= 1 using index i_g2(+);
select count(*), sum(id), min(id), max(id) from pn where mod(a, b) >= 1 using index none;

-- Case 7 reads the table pp and its index i_d that Case 1 created
evaluate 'Case 7: the partitioned table as the inner side of a nested loop join returns the rows of the join without the index';
--@queryplan
select /*+ ordered use_nl */ count(*), sum(pp.id), min(pp.id), max(pp.id) from drv d, pp where abs(pp.a) = d.v using index i_d(+);
select /*+ ordered use_nl */ count(*), sum(pn.id), min(pn.id), max(pn.id) from drv d, pn where abs(pn.a) = d.v using index none;
--@queryplan
select /*+ ordered use_nl */ count(*), sum(pp.id), min(pp.id), max(pp.id) from pn d, pp where d.id <= 60 and pp.id = d.id * 49 and abs(pp.a) = abs(mod(d.id * 49, 11) - 5) using index i_d(+), d.none;
select /*+ ordered use_hash */ count(*), sum(e.id), min(e.id), max(e.id) from pn d, pn e where d.id <= 60 and e.id = d.id * 49 and abs(e.a) = abs(mod(d.id * 49, 11) - 5) using index none;

-- Case 8 reads the tables that Cases 1 to 6 created
evaluate 'Case 8: partition indexes have the column names and directions of the parent index';
select class_name, index_name, key_order, asc_desc, key_attr_name from db_index_key where class_name in ('pp', 'ps', 'pg', 'plate', 'prn', 'pch', 'pg2') and index_name not like 'pk%' order by class_name, index_name, key_order;
select d.class_name, c.class_name, c.index_name, c.key_order, c.asc_desc, c.key_attr_name from db_index_key c, db_partition d where d.class_name in ('pp', 'ps', 'pg', 'plate', 'prn', 'pch', 'pg2') and c.class_name = d.partition_class_name and c.owner_name = d.owner_name and c.index_name not like 'pk%' order by d.class_name, c.class_name, c.index_name, c.key_order;

evaluate 'Case 9: a parallel index scan of the partitioned table returns the rows of the serial scan and of the table without the index';
-- 40,000 rows in two partitions: i_bp of each partition holds about 75 to 80 pages, past the parallel index scan threshold of 32 pages under CTP (test_mode), so that the scan of each partition runs in parallel
create table bn (id int primary key, a int, c varchar(40));
insert into bn select rownum, mod(rownum, 11) - 5, md5(rownum) from db_class x1, db_class x2, db_class x3 limit 40000;
create table bp (id int primary key, a int, c varchar(40)) partition by range (id) (partition p0 values less than (20001), partition p1 values less than maxvalue);
insert into bp select * from bn;
create index i_bp on bp (abs(a) desc, c);
set trace on;
select /*+ parallel(4) */ count(*), sum(id), min(id), max(id) from bp where abs(a) >= 3 using index i_bp(+);
show trace;
select /*+ no_parallel_scan */ count(*), sum(id), min(id), max(id) from bp where abs(a) >= 3 using index i_bp(+);
show trace;
set trace off;
select count(*), sum(id), min(id), max(id) from bn where abs(a) >= 3 using index none;

-- Case 10 reads the rows of pn from the setup
evaluate 'Case 10: OWNER TO, PROMOTE PARTITION and ALTER MODIFY keep the DESC function key';
create user u_fidx;
create table pown (id int primary key, a int, b int);
insert into pown select * from pn;
create index i_ow on pown (abs(a) desc, b);
alter table pown owner to u_fidx;
create table powp (id int primary key, a int, b int) partition by range (id) (partition p0 values less than (1000), partition p1 values less than maxvalue);
insert into powp select * from pn;
create index i_op on powp (abs(a) desc, b);
alter table powp owner to u_fidx;
create table ppr (id int primary key, a int, b int) partition by range (id) (partition p0 values less than (1000), partition p1 values less than maxvalue);
insert into ppr select * from pn;
create index i_pr on ppr (abs(a) desc, b);
alter table ppr promote partition p0;
create table pmd (id int primary key, a int, b int) partition by range (id) (partition p0 values less than (1000), partition p1 values less than maxvalue);
insert into pmd select * from pn;
create index i_md on pmd (abs(a) desc, b);
alter table pmd modify a bigint;
select owner_name, class_name, index_name, key_order, asc_desc, key_attr_name from db_index_key where class_name in ('pown', 'powp', 'powp__p__p0', 'powp__p__p1', 'ppr', 'ppr__p__p0', 'ppr__p__p1', 'pmd', 'pmd__p__p0', 'pmd__p__p1') and index_name not like 'pk%' order by owner_name, class_name, index_name, key_order;
select count(*), sum(id), min(id), max(id) from u_fidx.pown where abs(a) >= 3 and b < 30 using index i_ow(+);
select count(*), sum(id), min(id), max(id) from pn where abs(a) >= 3 and b < 30 using index none;
select count(*), sum(id), min(id), max(id) from u_fidx.powp where abs(a) >= 3 and b < 30 using index i_op(+);
select count(*), sum(id), min(id), max(id) from pn where abs(a) >= 3 and b < 30 using index none;
select count(*), sum(id), min(id), max(id) from ppr__p__p0 where abs(a) >= 3 and b < 30 using index i_pr(+);
select count(*), sum(id), min(id), max(id) from pn where id < 1000 and abs(a) >= 3 and b < 30 using index none;
select count(*), sum(id), min(id), max(id) from ppr where abs(a) >= 3 and b < 30 using index i_pr(+);
select count(*), sum(id), min(id), max(id) from pn where id >= 1000 and abs(a) >= 3 and b < 30 using index none;
select count(*), sum(id), min(id), max(id) from pmd where abs(a) >= 3 and b < 30 using index i_md(+);
select count(*), sum(id), min(id), max(id) from pn where abs(a) >= 3 and b < 30 using index none;

drop table if exists pn, pp, ps, pg, plate, prn, pch, nrn, nch, plike, pg2, drv, bn, bp, ppr, ppr__p__p0, pmd;
drop table if exists u_fidx.pown, u_fidx.powp;
drop user u_fidx;
