/**
 *  This test case verifies CBRD-27784: unique indexes, primary keys and foreign keys built from runs the merge sorter
 *  splits into buckets
 *
 *  The loader finds a duplicate key as two equal keys next to each other in the sorted stream, and a foreign key is
 *  checked against the index the build sorted. Each constraint is built on one table with index_sort_method=compare,
 *  with index_build_buffer_size 64K, whose runs are never split, and with a larger buffer, whose runs are 4MB or more
 *  and each split. Both builds must end the same way: the same error where a key repeats or has no parent, and
 *  otherwise an index that reads back with the same ids in the same positions as the 64K build and finds every row.
 *
 *  The larger buffer is 8M for a unique index, which PARALLEL 1 builds on one worker in three runs. ALTER TABLE takes
 *  no PARALLEL n, so a primary or a foreign key is built by up to 4 workers (CBRD-28919). Its larger buffer is 32M,
 *  with which each worker sorts its share of the rows in one run.
 *
 *  Coverage:
 *    Case 1:  UNIQUE (k, w) over distinct keys - the two builds read the same
 *    Case 2:  PRIMARY KEY (k, w) over distinct keys - the same
 *    Case 3:  the key of the first row repeated by the row 10000, in the same run of the unique index - every build fails
 *    Case 4:  the key of the first row repeated by the last row, in another run - every build fails
 *    Case 5:  FOREIGN KEY f with a row without a parent - both builds fail
 *    Case 6:  FOREIGN KEY f without that row - the two builds read the same
 *    Case 7:  the foreign key of Case 6 refuses a row without a parent
 */

drop table if exists tu;
drop table if exists p;
drop table if exists d;

create table tu (id int not null, k int not null, w char(200) not null, f char(200));

-- 100,000 rows: 3,125 heap pages in 49 sectors, over the 256 pages from which a build goes parallel and over the 16
-- sectors that 4 workers take. Each key ends in or is a CHAR(200), so a sort record takes about 230 bytes: 23 MB
-- in all, and 5.7 MB for each of 4 workers, over the 4 MB from which a run is split.
-- k is unique, and f takes 50 values scattered over the rows
insert into tu
  select n, mod (n * 7919, 100003), 'w', lpad (cast (mod (mod (n * 7919, 100003), 50) as varchar), 200, '0')
  from (select rownum as n from db_class a, db_class b, db_class c limit 100000) x
  order by n;

create table p (pk char(200) primary key);
insert into p select distinct f from tu;

-- the 64K build of each index read in index order: the index, the position and the id
create table d (tag varchar(10), r int, id int);

set system parameters 'index_sort_method=compare';

evaluate 'Case 1: UNIQUE (k, w) over distinct keys; result = 0 rows differ, 100000 rows';
set system parameters 'index_build_buffer_size=64K';
create unique index u_kw on tu (k, w);
insert into d select 'u', r, id from (select rownum as r, id from tu where k >= 0 using index u_kw) x;
drop index u_kw on tu;

set system parameters 'index_build_buffer_size=8M';
create unique index u_kw on tu (k, w) parallel 1;
select 'u', count(*) from ((select r, id from d where tag = 'u')
  difference (select rownum, id from tu where k >= 0 using index u_kw)) x;
select count(*) from tu where k >= 0 using index u_kw;
drop index u_kw on tu;

evaluate 'Case 2: PRIMARY KEY (k, w) over distinct keys; result = 0 rows differ, 100000 rows';
-- the 64K build of Case 1 has the same key, so d holds its order
set system parameters 'index_build_buffer_size=32M';
alter table tu add constraint pk_tu primary key (k, w);
select 'pk', count(*) from ((select r, id from d where tag = 'u')
  difference (select rownum, id from tu where k >= 0 using index pk_tu)) x;
select count(*) from tu where k >= 0 using index pk_tu;
alter table tu drop primary key;

evaluate 'Case 3: the key of the first row repeated by the row 10000; result = a unique violation from each of 4 builds';
update tu set k = 7919 where id = 10000;

set system parameters 'index_build_buffer_size=64K';
create unique index u_kw on tu (k, w);
alter table tu add constraint pk_tu primary key (k, w);
set system parameters 'index_build_buffer_size=8M';
create unique index u_kw on tu (k, w) parallel 1;
set system parameters 'index_build_buffer_size=32M';
alter table tu add constraint pk_tu primary key (k, w);

evaluate 'Case 4: the key of the first row repeated by the last row; result = a unique violation from each of 4 builds';
update tu set k = mod (10000 * 7919, 100003) where id = 10000;
update tu set k = 7919 where id = 100000;

set system parameters 'index_build_buffer_size=64K';
create unique index u_kw on tu (k, w);
alter table tu add constraint pk_tu primary key (k, w);
set system parameters 'index_build_buffer_size=8M';
create unique index u_kw on tu (k, w) parallel 1;
set system parameters 'index_build_buffer_size=32M';
alter table tu add constraint pk_tu primary key (k, w);

update tu set k = mod (100000 * 7919, 100003) where id = 100000;

evaluate 'Case 5: FOREIGN KEY f with a row without a parent; result = a foreign key error from each of 2 builds';
insert into tu values (100001, 100001, 'w', lpad ('99', 200, '0'));

set system parameters 'index_build_buffer_size=64K';
alter table tu add constraint fk_tu foreign key (f) references p (pk);
set system parameters 'index_build_buffer_size=32M';
alter table tu add constraint fk_tu foreign key (f) references p (pk);

evaluate 'Case 6: FOREIGN KEY f without that row; result = 0 rows differ, 100000 rows';
delete from tu where id = 100001;

set system parameters 'index_build_buffer_size=64K';
alter table tu add constraint fk_tu foreign key (f) references p (pk);
insert into d select 'fk', r, id from (select rownum as r, id from tu where f >= '' using index fk_tu) x;
alter table tu drop foreign key fk_tu;

set system parameters 'index_build_buffer_size=32M';
alter table tu add constraint fk_tu foreign key (f) references p (pk);
select 'fk', count(*) from ((select r, id from d where tag = 'fk')
  difference (select rownum, id from tu where f >= '' using index fk_tu)) x;
select count(*) from tu where f >= '' using index fk_tu;

-- the rows each 64K build found
select tag, count(*) from d group by tag order by 1;

set system parameters 'index_sort_method=default';
set system parameters 'index_build_buffer_size=default';

evaluate 'Case 7: the foreign key refuses a row without a parent; result = a foreign key error';
insert into tu values (100002, 100002, 'w', lpad ('99', 200, '0'));

drop table tu;
drop table p;
drop table d;
