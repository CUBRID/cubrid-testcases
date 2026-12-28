/**
 *  This test case verifies CBRD-29009: Skip the indexes without an updated column in an UPDATE of an MVCC table
 *
 *  An UPDATE compares the list of the columns it changes with the columns of each index, and skips an index that
 *  holds none of them before it builds the old and the new key. Until this change, tables under MVCC built and compared
 *  both keys of every index. The change is an optimization, so the results are the same with and without it, and
 *  this test case checks that no index is skipped that the UPDATE has to change.
 *  Each lookup reads an index with USING INDEX (+) and, except for one in Case 3, is followed by its twin with
 *  USING INDEX NONE, so the two results must match. Where a case checks a changed key, one lookup reads the new key
 *  and another reads the old key, because a range that holds both keys finds the row through a key that was left
 *  behind as well.
 *  The plan of the first lookup of each index shows that the index is read. CTP masks the digits of a plan, so the
 *  tables and indexes differ in letters.
 *  Each case ends with a DELETE of all rows, which fails when an index does not hold the current key of a row that
 *  belongs in it.
 *
 *  Coverage:
 *    Case 1:  UPDATE of a column that is in no index - each secondary index still finds the rows
 *    Case 2:  UPDATE of a column that is only an argument of a function index - the new key finds the row and the old key finds none
 *    Case 3:  UPDATE of a column that only a filter predicate reads - the filter index holds the rows inside the filter
 *    Case 4:  an indexed column with an ON UPDATE default that the statement does not name - the new key finds the row and the old key finds none
 *    Case 5:  ON UPDATE SET NULL and ON DELETE SET NULL of a foreign key - the old key finds no row, and the index on (n, pid) finds the row under NULL
 *    Case 6:  UPDATE of a partitioned table - the index on a finds the rows, also after a row moved to another partition
 *    Case 7:  UPDATE of rows stored before ADD COLUMN - the indexes of the added columns find the rows
 *    Case 8:  UPDATE of columns added after partitioning - the indexes of the added columns find the rows
 *    Case 9:  UPDATE through a superclass - the unique index shared with the subclass finds the rows of both
 *    Case 10: UPDATE of a table with an UPDATE trigger - the new key finds the row and the old key finds none
 *    Case 11: UPDATE of an indexed column and of a column in no index - only the keys of the changed column move
 *    Case 12: UPDATE of several rows that fails on a unique violation - each secondary index still finds the old keys
 *    Case 13: ROLLBACK of an UPDATE at each isolation level - each secondary index finds the old keys again
 */

drop table if exists u29009_plain, u29009_fn, u29009_fl, u29009_ts, u29009_upnull, u29009_delnull, u29009_par, u29009_pt, u29009_old, u29009_addrange, u29009_addhash, u29009_sub, u29009_sup, u29009_tr, u29009_trlog, u29009_mix, u29009_uq, u29009_rb;

evaluate 'Case 1: UPDATE of a column that is in no index - each secondary index still finds the rows';
create table u29009_plain (id int primary key, a int, v varchar(20), n int);
create index u29009_plain_av on u29009_plain (a, v);
create unique index u29009_plain_va on u29009_plain (v, a);
insert into u29009_plain values (1, 10, 'a', 0), (2, 20, 'b', 5), (3, null, 'c', 7);
update u29009_plain set n = n + 1;
--@queryplan
select id, a, v, n from u29009_plain where a > 0 using index u29009_plain_av(+) order by id;
select id, a, v, n from u29009_plain where a > 0 using index none order by id;
--@queryplan
select id, a, v, n from u29009_plain where v > '' using index u29009_plain_va(+) order by id;
select id, a, v, n from u29009_plain where v > '' using index none order by id;
delete from u29009_plain;

evaluate 'Case 2: UPDATE of a column that is only an argument of a function index - the new key finds the row and the old key finds none';
create table u29009_fn (id int primary key, b varchar(20), v varchar(20), c int, n int);
create index u29009_fn_upper on u29009_fn (upper(b));
create index u29009_fn_nvl on u29009_fn (nvl(b, v));
create index u29009_fn_mod on u29009_fn (mod(c, 7));
insert into u29009_fn values (1, 'a', 'p', 1, 0), (2, null, 'q', 2, 0), (3, 'c', 'r', 3, 0);
update u29009_fn set b = 'x' where id = 1;
update u29009_fn set v = 'y' where id = 2;
update u29009_fn set c = 6 where id = 3;
--@queryplan
select id, b, n from u29009_fn where upper(b) = 'X' using index u29009_fn_upper(+);
select id, b, n from u29009_fn where upper(b) = 'X' using index none;
select id, b, n from u29009_fn where upper(b) = 'A' using index u29009_fn_upper(+);
select id, b, n from u29009_fn where upper(b) = 'A' using index none;
--@queryplan
select id, b, v from u29009_fn where nvl(b, v) = 'y' using index u29009_fn_nvl(+);
select id, b, v from u29009_fn where nvl(b, v) = 'y' using index none;
select id, b, v from u29009_fn where nvl(b, v) = 'q' using index u29009_fn_nvl(+);
select id, b, v from u29009_fn where nvl(b, v) = 'q' using index none;
--@queryplan
select id, c from u29009_fn where mod(c, 7) = 6 using index u29009_fn_mod(+);
select id, c from u29009_fn where mod(c, 7) = 6 using index none;
select id, c from u29009_fn where mod(c, 7) = 3 using index u29009_fn_mod(+);
select id, c from u29009_fn where mod(c, 7) = 3 using index none;
-- n is no argument of the three functions
update u29009_fn set n = n + id;
select id, b, n from u29009_fn where upper(b) > '' using index u29009_fn_upper(+) order by id;
select id, b, n from u29009_fn where upper(b) > '' using index none order by id;
select id, b, v, n from u29009_fn where nvl(b, v) > '' using index u29009_fn_nvl(+) order by id;
select id, b, v, n from u29009_fn where nvl(b, v) > '' using index none order by id;
select id, c, n from u29009_fn where mod(c, 7) >= 0 using index u29009_fn_mod(+) order by id;
select id, c, n from u29009_fn where mod(c, 7) >= 0 using index none order by id;
delete from u29009_fn;

-- the row with id 1 stays inside the filter, 2 leaves it, 3 enters it and 4 stays outside
-- a is NOT NULL, because a filter index whose predicate reads no key column needs a key column that is NOT NULL
evaluate 'Case 3: UPDATE of a column that only a filter predicate reads - the filter index holds the rows inside the filter';
create table u29009_fl (id int primary key, a int not null, n int, m int);
create index u29009_fl_a on u29009_fl (a) where n > 5;
insert into u29009_fl values (1, 10, 6, 0), (2, 20, 6, 0), (3, 30, 1, 0), (4, 40, 1, 0);
update u29009_fl set n = case id when 1 then 7 when 2 then 0 when 3 then 9 else 2 end;
--@queryplan
select id, a, n from u29009_fl where a > 0 and n > 5 using index u29009_fl_a(+) order by id;
select id, a, n from u29009_fl where a > 0 and n > 5 using index none order by id;
-- without the filter predicate in WHERE, the forced index returns the row of each key it holds, so a key left behind for
-- the row with id 2 would show here, and this query has no twin
select id, a, n from u29009_fl where a > 0 using index u29009_fl_a(+) order by id;
-- m is neither in the index nor in the predicate
update u29009_fl set m = m + id;
select id, a, n, m from u29009_fl where a > 0 and n > 5 using index u29009_fl_a(+) order by id;
select id, a, n, m from u29009_fl where a > 0 and n > 5 using index none order by id;
-- the key column changes while the row stays inside the filter
update u29009_fl set a = 11 where id = 1;
select id, a, n from u29009_fl where a = 11 and n > 5 using index u29009_fl_a(+);
select id, a, n from u29009_fl where a = 11 and n > 5 using index none;
select id, a, n from u29009_fl where a = 10 and n > 5 using index u29009_fl_a(+);
select id, a, n from u29009_fl where a = 10 and n > 5 using index none;
delete from u29009_fl;

-- ts takes the current time, so the queries print no ts
evaluate 'Case 4: an indexed column with an ON UPDATE default that the statement does not name - the new key finds the row and the old key finds none';
create table u29009_ts (id int primary key, n int, ts datetime default current_datetime on update current_datetime);
create index u29009_ts_ts on u29009_ts (ts, id);
insert into u29009_ts values (1, 0, datetime'2000-01-01 00:00:00'), (2, 0, datetime'2000-01-01 00:00:00'), (3, 0, datetime'2000-01-01 00:00:00'), (4, 0, datetime'2000-01-01 00:00:00');
update u29009_ts set n = 1 where id = 1;
insert into u29009_ts (id, n) values (2, 0) on duplicate key update n = 2;
merge into u29009_ts using (select 3 as id from db_root) s on (u29009_ts.id = s.id) when matched then update set u29009_ts.n = 3;
--@queryplan
select id, n from u29009_ts where ts > datetime'2001-01-01 00:00:00' using index u29009_ts_ts(+) order by id;
select id, n from u29009_ts where ts > datetime'2001-01-01 00:00:00' using index none order by id;
select id, n from u29009_ts where ts = datetime'2000-01-01 00:00:00' using index u29009_ts_ts(+) order by id;
select id, n from u29009_ts where ts = datetime'2000-01-01 00:00:00' using index none order by id;
delete from u29009_ts;

evaluate 'Case 5: ON UPDATE SET NULL and ON DELETE SET NULL of a foreign key - the old key finds no row, and the index on (n, pid) finds the row under NULL';
create table u29009_par (id int, n int, constraint u29009_par_pk primary key (id));
create table u29009_upnull (id int primary key, pid int, n int, constraint u29009_upnull_fk foreign key (pid) references u29009_par (id) on update set null);
create table u29009_delnull (id int primary key, pid int, n int, constraint u29009_delnull_fk foreign key (pid) references u29009_par (id) on delete set null);
create index u29009_upnull_np on u29009_upnull (n, pid);
create index u29009_delnull_np on u29009_delnull (n, pid);
insert into u29009_par values (1, 0), (2, 0), (3, 0);
insert into u29009_upnull values (10, 1, 5), (11, 3, 5);
insert into u29009_delnull values (20, 2, 5), (21, 3, 5);
-- the UPDATE reaches the child row with id 10, and the DELETE the child row with id 20
update u29009_par set id = 4 where id = 1;
delete from u29009_par where id = 2;
--@queryplan
select id, pid, n from u29009_upnull where pid > 0 using index u29009_upnull_fk(+) order by id;
select id, pid, n from u29009_upnull where pid > 0 using index none order by id;
--@queryplan
select id, pid, n from u29009_upnull where n = 5 and pid is null using index u29009_upnull_np(+);
select id, pid, n from u29009_upnull where n = 5 and pid is null using index none;
select id, pid, n from u29009_upnull where n = 5 and pid = 1 using index u29009_upnull_np(+);
select id, pid, n from u29009_upnull where n = 5 and pid = 1 using index none;
--@queryplan
select id, pid, n from u29009_delnull where pid > 0 using index u29009_delnull_fk(+) order by id;
select id, pid, n from u29009_delnull where pid > 0 using index none order by id;
--@queryplan
select id, pid, n from u29009_delnull where n = 5 and pid is null using index u29009_delnull_np(+);
select id, pid, n from u29009_delnull where n = 5 and pid is null using index none;
select id, pid, n from u29009_delnull where n = 5 and pid = 2 using index u29009_delnull_np(+);
select id, pid, n from u29009_delnull where n = 5 and pid = 2 using index none;
-- n of the parent is in no index, and the foreign keys reference its primary key
update u29009_par set n = n + id;
--@queryplan
select id, n from u29009_par where id > 0 using index u29009_par_pk(+) order by id;
select id, n from u29009_par where id > 0 using index none order by id;
delete from u29009_upnull;
delete from u29009_delnull;
delete from u29009_par;

evaluate 'Case 6: UPDATE of a partitioned table - the index on a finds the rows, also after a row moved to another partition';
create table u29009_pt (id int, a int, c int, n int, primary key (id, c)) partition by range (c) (partition p_low values less than (100), partition p_high values less than maxvalue);
create index u29009_pt_a on u29009_pt (a);
insert into u29009_pt values (1, 10, 1, 0), (2, 20, 2, 0), (3, 30, 200, 0);
update u29009_pt set n = n + id;
--@queryplan
select id, a, c, n from u29009_pt where a > 0 using index u29009_pt_a(+) order by id;
select id, a, c, n from u29009_pt where a > 0 using index none order by id;
-- the row with id 1 moves from p_low to p_high and keeps a
update u29009_pt set c = c + 100 where id = 1;
select id, a, c, n from u29009_pt where a = 10 using index u29009_pt_a(+);
select id, a, c, n from u29009_pt where a = 10 using index none;
select id, a, c, n from u29009_pt partition (p_high) order by id;
update u29009_pt set a = a + 1 where id in (1, 2);
select id, a, c, n from u29009_pt where a in (11, 21) using index u29009_pt_a(+) order by id;
select id, a, c, n from u29009_pt where a in (11, 21) using index none order by id;
select id, a, c, n from u29009_pt where a in (10, 20) using index u29009_pt_a(+) order by id;
select id, a, c, n from u29009_pt where a in (10, 20) using index none order by id;
delete from u29009_pt;

-- the rows with id 1 and 2 hold no value of z, w and y: z reads the default at ADD COLUMN, not the later one
evaluate 'Case 7: UPDATE of rows stored before ADD COLUMN - the indexes of the added columns find the rows';
create table u29009_old (id int primary key, n int);
insert into u29009_old values (1, 0), (2, 0);
alter table u29009_old add column z int default 7;
alter table u29009_old add column w varchar(10) default 'w';
alter table u29009_old add column y int;
create index u29009_old_z on u29009_old (z, id);
create index u29009_old_w on u29009_old (w);
create index u29009_old_y on u29009_old (id, y);
alter table u29009_old alter column z set default 9;
insert into u29009_old (id, n) values (3, 0);
update u29009_old set n = n + id;
--@queryplan
select id, n, z from u29009_old where z = 7 using index u29009_old_z(+) order by id;
select id, n, z from u29009_old where z = 7 using index none order by id;
select id, n, z from u29009_old where z = 9 using index u29009_old_z(+) order by id;
select id, n, z from u29009_old where z = 9 using index none order by id;
--@queryplan
select id, n, y from u29009_old where id > 0 and y is null using index u29009_old_y(+) order by id;
select id, n, y from u29009_old where id > 0 and y is null using index none order by id;
update u29009_old set w = 'x' where id = 2;
--@queryplan
select id, n, w from u29009_old where w = 'x' using index u29009_old_w(+);
select id, n, w from u29009_old where w = 'x' using index none;
select id, n, w from u29009_old where w = 'w' using index u29009_old_w(+) order by id;
select id, n, w from u29009_old where w = 'w' using index none order by id;
delete from u29009_old;

-- u29009_addrange also loses a column and gets new partitions between the two added columns
evaluate 'Case 8: UPDATE of columns added after partitioning - the indexes of the added columns find the rows';
create table u29009_addrange (id int, c int, d int, n int, primary key (id, c)) partition by range (c) (partition p_low values less than (100), partition p_high values less than maxvalue);
insert into u29009_addrange values (1, 1, 0, 0), (2, 150, 0, 0), (3, 250, 0, 0);
alter table u29009_addrange add column z int default 7;
create index u29009_addrange_z on u29009_addrange (z, id);
update u29009_addrange set z = 8 where id = 1;
alter table u29009_addrange drop column d;
alter table u29009_addrange reorganize partition p_high into (partition p_mid values less than (200), partition p_top values less than maxvalue);
alter table u29009_addrange add column m int default 0;
create index u29009_addrange_m on u29009_addrange (m, id);
update u29009_addrange set n = n + id;
update u29009_addrange set z = 9 where id = 2;
update u29009_addrange set m = 1 where id = 3;
--@queryplan
select id, c, n, z from u29009_addrange where z in (8, 9) using index u29009_addrange_z(+) order by id;
select id, c, n, z from u29009_addrange where z in (8, 9) using index none order by id;
select id, c, n, z from u29009_addrange where z = 7 using index u29009_addrange_z(+) order by id;
select id, c, n, z from u29009_addrange where z = 7 using index none order by id;
--@queryplan
select id, c, n, m from u29009_addrange where m = 1 using index u29009_addrange_m(+) order by id;
select id, c, n, m from u29009_addrange where m = 1 using index none order by id;
select id, c, n, m from u29009_addrange where m = 0 using index u29009_addrange_m(+) order by id;
select id, c, n, m from u29009_addrange where m = 0 using index none order by id;
delete from u29009_addrange;
create table u29009_addhash (id int primary key, n int) partition by hash (id) partitions 3;
insert into u29009_addhash values (1, 0), (2, 0), (3, 0), (4, 0);
alter table u29009_addhash add column y int default 5;
alter table u29009_addhash coalesce partition 1;
create index u29009_addhash_y on u29009_addhash (y, id);
update u29009_addhash set n = n + id;
update u29009_addhash set y = 6 where id in (2, 3);
--@queryplan
select id, n, y from u29009_addhash where y = 6 using index u29009_addhash_y(+) order by id;
select id, n, y from u29009_addhash where y = 6 using index none order by id;
select id, n, y from u29009_addhash where y = 5 using index u29009_addhash_y(+) order by id;
select id, n, y from u29009_addhash where y = 5 using index none order by id;
delete from u29009_addhash;

evaluate 'Case 9: UPDATE through a superclass - the unique index shared with the subclass finds the rows of both';
create table u29009_sup (id int, a int, n int, constraint u29009_sup_a unique (a));
create table u29009_sub under u29009_sup (b int);
insert into u29009_sup (id, a, n) values (1, 10, 0), (2, 20, 0);
insert into u29009_sub (id, a, n, b) values (3, 30, 0, 0), (4, 40, 0, 0);
update all u29009_sup set n = n + id;
update u29009_sub set b = b + id;
--@queryplan
select id, a, n from all u29009_sup where a > 0 using index u29009_sup_a(+) order by id;
select id, a, n from all u29009_sup where a > 0 using index none order by id;
update all u29009_sup set a = a + 1000 where id in (1, 3);
select id, a, n from all u29009_sup where a in (1010, 1030) using index u29009_sup_a(+) order by id;
select id, a, n from all u29009_sup where a in (1010, 1030) using index none order by id;
select id, a, n from all u29009_sup where a in (10, 30) using index u29009_sup_a(+) order by id;
select id, a, n from all u29009_sup where a in (10, 30) using index none order by id;
select id, a, n, b from u29009_sub order by id;
delete from all u29009_sup;

-- the UPDATE of a table with an UPDATE trigger brings no list of changed columns, so it skips no index
evaluate 'Case 10: UPDATE of a table with an UPDATE trigger - the new key finds the row and the old key finds none';
create table u29009_tr (id int primary key, a int, n int);
create table u29009_trlog (id int, n int);
create index u29009_tr_a on u29009_tr (a);
create trigger u29009_tr_upd after update on u29009_tr execute insert into u29009_trlog values (obj.id, obj.n);
insert into u29009_tr values (1, 10, 0), (2, 20, 0);
update u29009_tr set n = n + id;
--@queryplan
select id, a, n from u29009_tr where a > 0 using index u29009_tr_a(+) order by id;
select id, a, n from u29009_tr where a > 0 using index none order by id;
update u29009_tr set a = 11 where id = 1;
select id, a, n from u29009_tr where a = 11 using index u29009_tr_a(+);
select id, a, n from u29009_tr where a = 11 using index none;
select id, a, n from u29009_tr where a = 10 using index u29009_tr_a(+);
select id, a, n from u29009_tr where a = 10 using index none;
select id, n from u29009_trlog order by id, n;
delete from u29009_tr;

-- b is the second column of u29009_mix_ab and the first column of u29009_mix_ba, and u29009_mix_c does not hold it
evaluate 'Case 11: UPDATE of an indexed column and of a column in no index - only the keys of the changed column move';
create table u29009_mix (id int primary key, a int, b int, c int, n int);
create index u29009_mix_ab on u29009_mix (a, b);
create index u29009_mix_ba on u29009_mix (b, a);
create index u29009_mix_c on u29009_mix (c);
insert into u29009_mix values (1, 10, 100, 1000, 0), (2, 20, 200, 2000, 0);
update u29009_mix set b = 101, n = 1 where id = 1;
--@queryplan
select id, a, b, c, n from u29009_mix where a = 10 and b = 101 using index u29009_mix_ab(+);
select id, a, b, c, n from u29009_mix where a = 10 and b = 101 using index none;
select id, a, b, c, n from u29009_mix where a = 10 and b = 100 using index u29009_mix_ab(+);
select id, a, b, c, n from u29009_mix where a = 10 and b = 100 using index none;
--@queryplan
select id, a, b, c, n from u29009_mix where b = 101 using index u29009_mix_ba(+);
select id, a, b, c, n from u29009_mix where b = 101 using index none;
select id, a, b, c, n from u29009_mix where b = 100 using index u29009_mix_ba(+);
select id, a, b, c, n from u29009_mix where b = 100 using index none;
--@queryplan
select id, a, b, c, n from u29009_mix where c > 0 using index u29009_mix_c(+) order by id;
select id, a, b, c, n from u29009_mix where c > 0 using index none order by id;
delete from u29009_mix;

-- the UPDATE gives the row with id 1 a free key and the row with id 2 the key of the row with id 3
-- the error is expected, and its code depends on the ha_mode=yes of CTP: under HA, a unique violation of an UPDATE of
-- several rows has a code of its own
evaluate 'Case 12: UPDATE of several rows that fails on a unique violation - each secondary index still finds the old keys';
create table u29009_uq (id int primary key, a int, b int, n int);
create unique index u29009_uq_a on u29009_uq (a);
create index u29009_uq_b on u29009_uq (b);
insert into u29009_uq values (1, 10, 1, 0), (2, 20, 2, 0), (3, 30, 3, 0);
update u29009_uq set n = n + id;
update u29009_uq set a = case id when 1 then 11 else 30 end, n = 100 where id <= 2;
--@queryplan
select id, a, b, n from u29009_uq where a > 0 using index u29009_uq_a(+) order by id;
select id, a, b, n from u29009_uq where a > 0 using index none order by id;
select id, a, b, n from u29009_uq where a = 11 using index u29009_uq_a(+);
select id, a, b, n from u29009_uq where a = 11 using index none;
--@queryplan
select id, a, b, n from u29009_uq where b > 0 using index u29009_uq_b(+) order by id;
select id, a, b, n from u29009_uq where b > 0 using index none order by id;
delete from u29009_uq;

-- n is in no index, so the UPDATE skips u29009_rb_c and changes the key of u29009_rb_a
-- each level prints the isolation level that took effect
evaluate 'Case 13: ROLLBACK of an UPDATE at each isolation level - each secondary index finds the old keys again';
create table u29009_rb (id int primary key, a int, c int, n int);
create index u29009_rb_a on u29009_rb (a);
create index u29009_rb_c on u29009_rb (c);
insert into u29009_rb values (1, 10, 100, 0), (2, 20, 200, 0);
autocommit off;
set transaction isolation level read committed;
get transaction isolation level into :iso;
select :iso;
update u29009_rb set a = a + 1, n = n + id;
--@queryplan
select id, a, c, n from u29009_rb where a in (11, 21) using index u29009_rb_a(+) order by id;
select id, a, c, n from u29009_rb where a in (11, 21) using index none order by id;
select id, a, c, n from u29009_rb where a in (10, 20) using index u29009_rb_a(+) order by id;
select id, a, c, n from u29009_rb where a in (10, 20) using index none order by id;
--@queryplan
select id, a, c, n from u29009_rb where c > 0 using index u29009_rb_c(+) order by id;
select id, a, c, n from u29009_rb where c > 0 using index none order by id;
rollback;
select id, a, c, n from u29009_rb where a in (11, 21) using index u29009_rb_a(+) order by id;
select id, a, c, n from u29009_rb where a in (11, 21) using index none order by id;
select id, a, c, n from u29009_rb where a in (10, 20) using index u29009_rb_a(+) order by id;
select id, a, c, n from u29009_rb where a in (10, 20) using index none order by id;
select id, a, c, n from u29009_rb where c > 0 using index u29009_rb_c(+) order by id;
select id, a, c, n from u29009_rb where c > 0 using index none order by id;
commit;
set transaction isolation level repeatable read;
get transaction isolation level into :iso;
select :iso;
update u29009_rb set a = a + 1, n = n + id;
select id, a, c, n from u29009_rb where a in (11, 21) using index u29009_rb_a(+) order by id;
select id, a, c, n from u29009_rb where a in (11, 21) using index none order by id;
select id, a, c, n from u29009_rb where a in (10, 20) using index u29009_rb_a(+) order by id;
select id, a, c, n from u29009_rb where a in (10, 20) using index none order by id;
select id, a, c, n from u29009_rb where c > 0 using index u29009_rb_c(+) order by id;
select id, a, c, n from u29009_rb where c > 0 using index none order by id;
rollback;
select id, a, c, n from u29009_rb where a in (11, 21) using index u29009_rb_a(+) order by id;
select id, a, c, n from u29009_rb where a in (11, 21) using index none order by id;
select id, a, c, n from u29009_rb where a in (10, 20) using index u29009_rb_a(+) order by id;
select id, a, c, n from u29009_rb where a in (10, 20) using index none order by id;
select id, a, c, n from u29009_rb where c > 0 using index u29009_rb_c(+) order by id;
select id, a, c, n from u29009_rb where c > 0 using index none order by id;
commit;
set transaction isolation level serializable;
get transaction isolation level into :iso;
select :iso;
update u29009_rb set a = a + 1, n = n + id;
select id, a, c, n from u29009_rb where a in (11, 21) using index u29009_rb_a(+) order by id;
select id, a, c, n from u29009_rb where a in (11, 21) using index none order by id;
select id, a, c, n from u29009_rb where a in (10, 20) using index u29009_rb_a(+) order by id;
select id, a, c, n from u29009_rb where a in (10, 20) using index none order by id;
select id, a, c, n from u29009_rb where c > 0 using index u29009_rb_c(+) order by id;
select id, a, c, n from u29009_rb where c > 0 using index none order by id;
rollback;
select id, a, c, n from u29009_rb where a in (11, 21) using index u29009_rb_a(+) order by id;
select id, a, c, n from u29009_rb where a in (11, 21) using index none order by id;
select id, a, c, n from u29009_rb where a in (10, 20) using index u29009_rb_a(+) order by id;
select id, a, c, n from u29009_rb where a in (10, 20) using index none order by id;
select id, a, c, n from u29009_rb where c > 0 using index u29009_rb_c(+) order by id;
select id, a, c, n from u29009_rb where c > 0 using index none order by id;
commit;
set transaction isolation level read committed;
commit;
autocommit on;
delete from u29009_rb;

drop trigger u29009_tr_upd;
drop table u29009_plain, u29009_fn, u29009_fl, u29009_ts, u29009_upnull, u29009_delnull, u29009_par, u29009_pt, u29009_old, u29009_addrange, u29009_addhash, u29009_sub, u29009_sup, u29009_tr, u29009_trlog, u29009_mix, u29009_uq, u29009_rb;
