/**
 *  This test case verifies CBRD-28583: a query execution keeps the first cache fix of the latest
 *  representation of a class and lends it to the later requests of the same execution.
 *
 *  An UPDATE by primary key asked the class representation cache for the latest representation
 *  of its class eight times, and each request took the cache mutexes. With the fix, a query
 *  execution keeps the first fix of up to four classes on its thread and lends it to the later
 *  requests of the execution. A record of an older representation, a fifth class, and a request
 *  that brings the class record still go through the cache. The fix changes no result, so each
 *  case prints the rows its statements wrote, and the answer file is the same on a build without
 *  the fix. A regression shows as output that differs from this answer file, or as a debug build
 *  that stops on the assert in heap_classrepr_free_to_cache () when a representation that an execution
 *  lent is freed on another thread. cbrd_28583_parallel holds the cases with parallel plans.
 *
 *  Coverage:
 *    Case 1:  UPDATE and SELECT read records of two older representations
 *    Case 2:  INSERT and UPDATE right after ALTER TABLE read and write the new column
 *    Case 3:  UPDATE in place, UPDATE that moves rows to another partition, and DELETE
 *             over three partitions whose records predate ADD COLUMN
 *    Case 4:  UPDATEs over three, four, five and six classes, and a SELECT that joins six classes
 *    Case 5:  an UPDATE that fails on a unique key and one that fails on a foreign key
 *             change no row, and DML and ALTER TABLE on the same class run after them
 *    Case 6:  MERGE and INSERT ON DUPLICATE KEY UPDATE change records of two older representations
 *    Case 7:  the same UPDATE and SELECT run again from the plan cache, before and after ALTER TABLE,
 *             and the traces show which run of the UPDATE read its plan from the plan cache
 *    Case 8:  REPEATABLE READ UPDATE and DELETE in one transaction, read before and after COMMIT
 *    Case 9:  ADD COLUMN, an UPDATE of the new column and a DELETE are rolled back, and the old
 *             columns are read and updated after the rollback
 *    Case 10: a PL/CSQL function that reads the class is called in a SELECT and in an UPDATE of that class
 */

drop table if exists r28583_old, r28583_part, r28583_ja, r28583_jb, r28583_jc, r28583_jd, r28583_je, r28583_jf;
drop table if exists r28583_uk, r28583_fc, r28583_fp, r28583_mt, r28583_ms, r28583_rr, r28583_sf;


evaluate 'Case 1: UPDATE and SELECT read records of two older representations';
create table r28583_old (id int primary key, x int, s varchar(20));
insert into r28583_old select rownum, rownum * 10, 's' || rownum from db_class limit 10;
alter table r28583_old add column y int default 7;
-- rows 1 to 5 are written again with y; rows 6 to 10 keep the first representation, with s
update r28583_old set x = x + 100 where id <= 5;
alter table r28583_old drop column s;
-- rows 3 to 5 are of the second representation and rows 6 to 8 of the first
update r28583_old set y = y + id where id between 3 and 8;
select * from r28583_old order by id;


evaluate 'Case 2: INSERT and UPDATE right after ALTER TABLE read and write the new column';
alter table r28583_old add column z varchar(10) default 'z0';
insert into r28583_old (id, x) values (101, 1);
-- row 2 is of the second representation, row 9 of the first, and row 101 of the latest
update r28583_old set z = 'q' || id where id in (2, 9, 101);
select id, x, y, z from r28583_old order by id;


evaluate 'Case 3: UPDATE and DELETE over three partitions whose records predate ADD COLUMN';
create table r28583_part (id int primary key, v int) partition by range (id) (partition p0 values less than (10), partition p1 values less than (20), partition p2 values less than maxvalue);
insert into r28583_part select rownum, rownum * 10 from db_class limit 30;
alter table r28583_part add column w int default 1;
update r28583_part set v = v + 1, w = w + 1 where id in (5, 15, 25);
-- rows 7 to 9 move from p0 to p2, and rows 17 and 18 move from p1 to p0
update r28583_part set id = id + 100 where id between 7 and 9;
update r28583_part set id = id - 10 where id between 17 and 18;
delete from r28583_part where mod (id, 4) = 0;
select id, v, w from r28583_part__p__p0 order by id;
select id, v, w from r28583_part__p__p1 order by id;
select id, v, w from r28583_part__p__p2 order by id;


evaluate 'Case 4: UPDATEs over three, four, five and six classes, and a SELECT that joins six classes';
create table r28583_ja (id int primary key, v int);
create table r28583_jb (id int primary key, v int);
create table r28583_jc (id int primary key, v int);
create table r28583_jd (id int primary key, v int);
create table r28583_je (id int primary key, v int);
create table r28583_jf (id int primary key, v int);
insert into r28583_ja select rownum, rownum from db_class limit 5;
insert into r28583_jb select id, v * 10 from r28583_ja;
insert into r28583_jc select id, v * 100 from r28583_ja;
insert into r28583_jd select id, v * 1000 from r28583_ja;
insert into r28583_je select id, v * 10000 from r28583_ja;
insert into r28583_jf select id, v * 100000 from r28583_ja;
-- an execution keeps the representations of four classes: the first UPDATE stays below that set, the second fills it, and the next two ask for one and two classes more
update r28583_ja set v = (select jb.v + jc.v from r28583_jb jb, r28583_jc jc where jb.id = r28583_ja.id and jc.id = jb.id);
select id, v from r28583_ja order by id;
update r28583_ja set v = (select jb.v + jc.v + jd.v from r28583_jb jb, r28583_jc jc, r28583_jd jd where jb.id = r28583_ja.id and jc.id = jb.id and jd.id = jc.id);
select id, v from r28583_ja order by id;
update r28583_ja set v = (select jb.v + jc.v + jd.v + je.v from r28583_jb jb, r28583_jc jc, r28583_jd jd, r28583_je je where jb.id = r28583_ja.id and jc.id = jb.id and jd.id = jc.id and je.id = jd.id);
select id, v from r28583_ja order by id;
update r28583_ja set v = (select jb.v + jc.v + jd.v + je.v + jf.v from r28583_jb jb, r28583_jc jc, r28583_jd jd, r28583_je je, r28583_jf jf where jb.id = r28583_ja.id and jc.id = jb.id and jd.id = jc.id and je.id = jd.id and jf.id = je.id);
select id, v from r28583_ja order by id;
select ja.id, ja.v, jb.v, jc.v, jd.v, je.v, jf.v from r28583_ja ja, r28583_jb jb, r28583_jc jc, r28583_jd jd, r28583_je je, r28583_jf jf where jb.id = ja.id and jc.id = jb.id and jd.id = jc.id and je.id = jd.id and jf.id = je.id order by ja.id;


evaluate 'Case 5: UPDATE fails on a unique key and on a foreign key, then DML and ALTER TABLE run; result = two errors';
create table r28583_uk (id int primary key, k int unique, v int);
insert into r28583_uk values (1, 10, 100), (2, 20, 200), (3, 30, 300);
-- the error is expected: rows 1 and 2 take k = 30 of row 3; its code depends on the ha_mode=yes of CTP, under which a unique violation of an UPDATE of more than one row has a code of its own
update r28583_uk set k = 30, v = v + 1 where id <= 2;
select id, k, v from r28583_uk order by id;
update r28583_uk set k = 35, v = v + 1 where id <= 1;
alter table r28583_uk add column w int default 9;
update r28583_uk set w = w + id where id >= 2;
select id, k, v, w from r28583_uk order by id;
create table r28583_fp (id int primary key, name varchar(10));
create table r28583_fc (id int primary key, pid int, foreign key (pid) references r28583_fp (id) on delete cascade on update restrict);
insert into r28583_fp values (1, 'a'), (2, 'b'), (3, 'c');
insert into r28583_fc values (11, 1), (12, 2), (13, 2);
-- the error is expected: rows 12 and 13 refer to parent row 2, and the foreign key restricts its update
update r28583_fp set id = id + 100 where id >= 2;
select id, name from r28583_fp order by id;
select id, pid from r28583_fc order by id;
update r28583_fp set id = id + 100 where id = 3;
alter table r28583_fp add column note varchar(10) default 'n';
update r28583_fp set note = name || id where id in (1, 103);
delete from r28583_fp where id = 1;
select id, name, note from r28583_fp order by id;
select id, pid from r28583_fc order by id;


evaluate 'Case 6: MERGE and INSERT ON DUPLICATE KEY UPDATE change records of two older representations';
create table r28583_mt (id int primary key, x int, s varchar(10));
insert into r28583_mt select rownum, rownum, 's' || rownum from db_class limit 6;
alter table r28583_mt add column w int default 5;
-- rows 1 and 2 are written again with w; rows 3 to 6 keep the first representation
update r28583_mt set x = x + 10 where id <= 2;
alter table r28583_mt drop column s;
create table r28583_ms (id int primary key, x int);
insert into r28583_ms values (2, 20), (4, 40), (7, 70);
merge into r28583_mt t using r28583_ms s on (t.id = s.id) when matched then update set t.x = t.x + s.x, t.w = t.w + 1 when not matched then insert (id, x) values (s.id, s.x);
select id, x, w from r28583_mt order by id;
insert into r28583_mt (id, x) values (1, 0), (5, 0), (8, 80) on duplicate key update x = x + 1000, w = w * 10;
select id, x, w from r28583_mt order by id;


evaluate 'Case 7: the same UPDATE and SELECT run again from the plan cache, before and after ALTER TABLE; result = no Query Plan in the trace of the cached UPDATE, a Query Plan in that of the UPDATE after the ALTER';
-- Case 7 updates the rows of r28583_old that Cases 1 and 2 left
-- the second run of a statement text reads its plan from the plan cache (max_plan_cache_entries=1000 under CTP), and the ALTER TABLE drops it
-- a trace prints a Query Plan section for a plan compiled with trace on, and a show trace after a run from the plan cache prints the plan of an earlier compiled statement that no show trace has read, so the first run goes with trace off
update r28583_old set x = x + 1 where id between 4 and 7;
set trace on;
update r28583_old set x = x + 1 where id between 4 and 7;
show trace;
select id, x, y from r28583_old where id between 3 and 8 order by id;
select id, x, y from r28583_old where id between 3 and 8 order by id;
alter table r28583_old add column q int default 0;
update r28583_old set x = x + 1 where id between 4 and 7;
show trace;
set trace off;
update r28583_old set x = x + 1 where id between 4 and 7;
select id, x, y from r28583_old where id between 3 and 8 order by id;
select id, x, y from r28583_old where id between 3 and 8 order by id;


evaluate 'Case 8: REPEATABLE READ UPDATE and DELETE in one transaction, read before and after COMMIT';
create table r28583_rr (id int primary key, a int, c int);
create index i_r28583_rr_c on r28583_rr (c);
insert into r28583_rr select rownum, rownum * 2, rownum * 10 from db_class limit 10;
autocommit off;
set transaction isolation level repeatable read;
update r28583_rr set c = c + 1000 where id between 3 and 5;
delete from r28583_rr where id between 6 and 7;
select id, a, c from r28583_rr order by id;
commit;
select id, a, c from r28583_rr order by id;
commit;
set transaction isolation level read committed;


evaluate 'Case 9: ADD COLUMN, an UPDATE of the new column and a DELETE are rolled back, then the old columns are read and updated';
-- Case 8 turned off the commit after each statement, so the statements below up to the ROLLBACK are one transaction
alter table r28583_rr add column n int default 1;
update r28583_rr set n = n + id where id <= 4;
delete from r28583_rr where id = 10;
select id, c, n from r28583_rr order by id;
rollback;
select * from r28583_rr order by id;
update r28583_rr set a = a + 1, c = c + 1 where id <= 4;
select * from r28583_rr order by id;
commit;
autocommit on;


evaluate 'Case 10: a PL/CSQL function that reads the class is called in a SELECT and in an UPDATE of that class';
create table r28583_sf (id int primary key, v int);
insert into r28583_sf select rownum, rownum * 3 from db_class limit 8;
alter table r28583_sf add column w int default 2;
create or replace function r28583_f (k int) return int as
  n int;
begin
  select v * w into n from r28583_sf where id = k;
  return n;
end;
select id, r28583_f (id) from r28583_sf order by id;
update r28583_sf set v = r28583_f (id) + 100 where id <= 5;
select id, v, w from r28583_sf order by id;


drop function r28583_f;
drop table r28583_old, r28583_part, r28583_ja, r28583_jb, r28583_jc, r28583_jd, r28583_je, r28583_jf;
drop table r28583_uk, r28583_fc, r28583_fp, r28583_mt, r28583_ms, r28583_rr, r28583_sf;
