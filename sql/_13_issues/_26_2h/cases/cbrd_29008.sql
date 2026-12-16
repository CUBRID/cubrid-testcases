/**
 *  This test case verifies CBRD-29008: Filter index left stale by an UPDATE on a table that a foreign key references
 *
 *  Before the fix, an UPDATE whose SET clause named no primary key column took, for each filter index after
 *  the primary key, the attribute check result of the primary key that a foreign key references. When the old
 *  and the new row both satisfied the filter predicate, the UPDATE skipped that filter index, so the index kept
 *  the old key. A lookup of the new key then found no row, a lookup of the old key found the changed row, and a
 *  DELETE of the row or an UPDATE that took it out of the filter failed on the key missing from the index.
 *  The fix starts every index of the UPDATE from the result true.
 *  Each lookup reads the filter index with USING INDEX (+) and is followed by its twin with USING INDEX none,
 *  so the two results must match. The plan of the first lookup of each filter index shows that the filter
 *  index is read. CTP masks the digits of a plan, so the tables and indexes differ in letters.
 *
 *  Coverage:
 *    Case 1:  UPDATE of b, the column of the filter index - the new key finds the row and the old key finds none
 *    Case 2:  UPDATE of v, the leading column of a two-column filter index - the new key finds the row and the old key finds none
 *    Case 3:  UPDATE that moves a row into the filter - the new key finds the row
 *    Case 4:  INSERT ... ON DUPLICATE KEY UPDATE of b - the new key finds the row
 *    Case 5:  MERGE that updates b - the new key finds the row
 *    Case 6:  a foreign key that references a partitioned table - the new key finds the row
 *    Case 7:  DELETE of the row whose b Case 1 changed - the row is gone from the table and the index
 *    Case 8:  UPDATE that takes the row of Case 2 out of the filter - no key of the row is left
 *    Case 9:  the primary key column named in SET - the new key finds the row
 *    Case 10: a table that no foreign key references - the new key finds the row
 *    Case 11: a table with an UPDATE trigger - the new key finds the row
 */

drop table if exists f29008_upd_c, f29008_upd, f29008_odku_c, f29008_odku, f29008_merge_c, f29008_merge, f29008_part_c, f29008_part, f29008_pkset_c, f29008_pkset, f29008_nofk, f29008_trig_c, f29008_trig, f29008_trig_log;

-- f29008_upd_c references the row with id 3 only, so that Case 7 can delete the row with id 1
create table f29008_upd (id int primary key, b int, v varchar(20));
create table f29008_upd_c (id int primary key, pid int, foreign key (pid) references f29008_upd (id));
create index f29008_upd_b on f29008_upd (b) where b > 0;
create index f29008_upd_vb on f29008_upd (v, b) where b > 0;
insert into f29008_upd values (1, 1, 'a'), (2, 5, 'b'), (3, -1, 'c');
insert into f29008_upd_c values (10, 3);

evaluate 'Case 1: UPDATE of b, the column of the filter index - the new key finds the row and the old key finds none';
update f29008_upd set b = 2 where id = 1;
--@queryplan
select id, b, v from f29008_upd where b = 2 using index f29008_upd_b(+);
select id, b, v from f29008_upd where b = 2 using index none;
select id, b, v from f29008_upd where b = 1 using index f29008_upd_b(+);
select id, b, v from f29008_upd where b = 1 using index none;

evaluate 'Case 2: UPDATE of v, the leading column of a two-column filter index - the new key finds the row and the old key finds none';
update f29008_upd set v = 'bb' where id = 2;
--@queryplan
select id, b, v from f29008_upd where v = 'bb' and b > 0 using index f29008_upd_vb(+);
select id, b, v from f29008_upd where v = 'bb' and b > 0 using index none;
select id, b, v from f29008_upd where v = 'b' and b > 0 using index f29008_upd_vb(+);
select id, b, v from f29008_upd where v = 'b' and b > 0 using index none;

-- control: the old row is outside the filter, so the UPDATE only inserts the new key, with or without the fix
evaluate 'Case 3: UPDATE that moves a row into the filter - the new key finds the row';
update f29008_upd set b = 7 where id = 3;
select id, b, v from f29008_upd where b = 7 using index f29008_upd_b(+);
select id, b, v from f29008_upd where b = 7 using index none;

evaluate 'Case 4: INSERT ... ON DUPLICATE KEY UPDATE of b - the new key finds the row';
create table f29008_odku (id int primary key, b int);
create table f29008_odku_c (id int primary key, pid int, foreign key (pid) references f29008_odku (id));
create index f29008_odku_b on f29008_odku (b) where b > 0;
insert into f29008_odku values (1, 1);
insert into f29008_odku values (1, 5) on duplicate key update b = 2;
--@queryplan
select id, b from f29008_odku where b = 2 using index f29008_odku_b(+);
select id, b from f29008_odku where b = 2 using index none;

evaluate 'Case 5: MERGE that updates b - the new key finds the row';
create table f29008_merge (id int primary key, b int);
create table f29008_merge_c (id int primary key, pid int, foreign key (pid) references f29008_merge (id));
create index f29008_merge_b on f29008_merge (b) where b > 0;
insert into f29008_merge values (1, 1);
merge into f29008_merge using (select 1 as id from db_root) s on (f29008_merge.id = s.id) when matched then update set f29008_merge.b = 2;
--@queryplan
select id, b from f29008_merge where b = 2 using index f29008_merge_b(+);
select id, b from f29008_merge where b = 2 using index none;

evaluate 'Case 6: a foreign key that references a partitioned table - the new key finds the row';
create table f29008_part (id int primary key, b int) partition by hash (id) partitions 2;
create table f29008_part_c (id int primary key, pid int, foreign key (pid) references f29008_part (id));
create index f29008_part_b on f29008_part (b) where b > 0;
insert into f29008_part values (1, 1);
update f29008_part set b = 2 where id = 1;
--@queryplan
select id, b from f29008_part where b = 2 using index f29008_part_b(+);
select id, b from f29008_part where b = 2 using index none;

-- before the fix, the filter index of the row with id 1 still holds the key 1, so the DELETE cannot find the key 2
evaluate 'Case 7: DELETE of the row whose b Case 1 changed - the row is gone from the table and the index';
delete from f29008_upd where id = 1;
select id, b, v from f29008_upd where b > 0 using index f29008_upd_b(+) order by id;
select id, b, v from f29008_upd where b > 0 using index none order by id;
select id, b, v from f29008_upd order by id;

-- the row with id 2 holds v = 'bb' and b = 5 since Case 2
evaluate 'Case 8: UPDATE that takes the row of Case 2 out of the filter - no key of the row is left';
update f29008_upd set b = -1 where id = 2;
select id, b, v from f29008_upd where v > '' and b > 0 using index f29008_upd_vb(+) order by id;
select id, b, v from f29008_upd where v > '' and b > 0 using index none order by id;
select id, b, v from f29008_upd order by id;

-- control: the SET clause names the primary key column, so the UPDATE checks the filter index, with or without the fix
evaluate 'Case 9: the primary key column named in SET - the new key finds the row';
create table f29008_pkset (id int primary key, b int);
create table f29008_pkset_c (id int primary key, pid int, foreign key (pid) references f29008_pkset (id));
create index f29008_pkset_b on f29008_pkset (b) where b > 0;
insert into f29008_pkset values (1, 1);
update f29008_pkset set id = id, b = 2 where id = 1;
--@queryplan
select id, b from f29008_pkset where b = 2 using index f29008_pkset_b(+);
select id, b from f29008_pkset where b = 2 using index none;

-- control: no foreign key references the table, so the UPDATE checks the filter index, with or without the fix
evaluate 'Case 10: a table that no foreign key references - the new key finds the row';
create table f29008_nofk (id int primary key, b int);
create index f29008_nofk_b on f29008_nofk (b) where b > 0;
insert into f29008_nofk values (1, 1);
update f29008_nofk set b = 2 where id = 1;
--@queryplan
select id, b from f29008_nofk where b = 2 using index f29008_nofk_b(+);
select id, b from f29008_nofk where b = 2 using index none;

-- control: an UPDATE trigger makes the UPDATE apply the row without the list of SET columns, with or without the fix
evaluate 'Case 11: a table with an UPDATE trigger - the new key finds the row';
create table f29008_trig (id int primary key, b int);
create table f29008_trig_c (id int primary key, pid int, foreign key (pid) references f29008_trig (id));
create table f29008_trig_log (id int, b int);
create index f29008_trig_b on f29008_trig (b) where b > 0;
create trigger f29008_trig_upd after update on f29008_trig execute insert into f29008_trig_log values (obj.id, obj.b);
insert into f29008_trig values (1, 1);
update f29008_trig set b = 2 where id = 1;
--@queryplan
select id, b from f29008_trig where b = 2 using index f29008_trig_b(+);
select id, b from f29008_trig where b = 2 using index none;
select id, b from f29008_trig_log order by id;

drop trigger f29008_trig_upd;
drop table f29008_upd_c, f29008_upd, f29008_odku_c, f29008_odku, f29008_merge_c, f29008_merge, f29008_part_c, f29008_part, f29008_pkset_c, f29008_pkset, f29008_nofk, f29008_trig_c, f29008_trig, f29008_trig_log;
