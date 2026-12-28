-- CBRD-28896: a unique index built over a class hierarchy keeps the class of every row
--
-- A primary key or a unique index of a class with subclasses is one B+tree for the whole hierarchy, and each
-- entry tells the class of its row: a query on one class reads the shared index and takes the entries of that
-- class alone. The build reads the heap of every class and sorts their keys together, and a sort record of a
-- subclass carries the class of its row to the leaves, while a record of the class that owns the index does
-- not. pa owns the keys, ch is under pa and gc is under ch. Each class holds 40000 rows and their keys
-- alternate (pa 3n, ch 3n + 1, gc 3n + 2), so the three classes lie next to each other all along the leaves.
-- The index is built with 16M (one run), with 256K and each sorter (runs written out and merged) and as a
-- primary key, and every build must give each class its own 40000 rows and the hierarchy all 120000, in the
-- order of the heap sorted by the query sort. An entry under the wrong class would move rows from one class
-- to another. Then a key that repeats in two classes, or in one subclass, must fail the build, a hierarchy
-- whose top class is empty must build, and the keys longer than a page of a subclass must keep their class.

drop table if exists gc;
drop table if exists ch;
drop table if exists pa;
drop table if exists sig;

create table pa (id int not null, k int not null, s varchar(40) collate utf8_bin, p char(100));
create table ch under pa (c int);
create table gc under ch (g int);
insert into pa select n, n * 3, concat ('s', lpad (mod (n * 7919, 120011) * 3, 7, '0')), 'p'
  from (select rownum as n from db_class a, db_class b, db_class c limit 40000) x;
insert into ch select n + 100000, n * 3 + 1, concat ('s', lpad (mod (n * 7919, 120011) * 3 + 1, 7, '0')), 'p', n
  from (select rownum as n from db_class a, db_class b, db_class c limit 40000) x;
insert into gc select n + 200000, n * 3 + 2, concat ('s', lpad (mod (n * 7919, 120011) * 3 + 2, 7, '0')), 'p', n, n
  from (select rownum as n from db_class a, db_class b, db_class c limit 40000) x;

create table sig (tag varchar(10), cfg varchar(20), cls varchar(10), cnt int, sg bigint);

evaluate 'Case 1: every build, of one run or of runs merged by either sorter, gives each class its own rows';

-- the reference: each class and the hierarchy in key order, with no index
insert into sig select 'k', 'heap', 'pa', count (*), sum (mod (cast (r as bigint) * id, 1000003))
  from (select rownum as r, id from (select id from pa where k >= 0 using index none order by k) y) x;
insert into sig select 'k', 'heap', 'ch', count (*), sum (mod (cast (r as bigint) * id, 1000003))
  from (select rownum as r, id from (select id from ch where k >= 0 using index none order by k) y) x;
insert into sig select 'k', 'heap', 'gc', count (*), sum (mod (cast (r as bigint) * id, 1000003))
  from (select rownum as r, id from (select id from gc where k >= 0 using index none order by k) y) x;
insert into sig select 's', 'heap', 'pa', count (*), sum (mod (cast (r as bigint) * id, 1000003))
  from (select rownum as r, id from (select id from pa where s >= '' using index none order by s) y) x;
insert into sig select 's', 'heap', 'ch', count (*), sum (mod (cast (r as bigint) * id, 1000003))
  from (select rownum as r, id from (select id from ch where s >= '' using index none order by s) y) x;
insert into sig select 's', 'heap', 'gc', count (*), sum (mod (cast (r as bigint) * id, 1000003))
  from (select rownum as r, id from (select id from gc where s >= '' using index none order by s) y) x;

-- INT key: one run
set system parameters 'index_build_buffer_size=16M';
create unique index u_k on pa (k);
insert into sig select 'k', '16M', 'pa', count (*), sum (mod (cast (r as bigint) * id, 1000003)) from (select rownum as r, id from pa where k >= 0 using index u_k) x;
insert into sig select 'k', '16M', 'ch', count (*), sum (mod (cast (r as bigint) * id, 1000003)) from (select rownum as r, id from ch where k >= 0 using index u_k) x;
insert into sig select 'k', '16M', 'gc', count (*), sum (mod (cast (r as bigint) * id, 1000003)) from (select rownum as r, id from gc where k >= 0 using index u_k) x;
select count (*) from all pa where k >= 0 using index u_k;
drop index u_k on pa;

-- INT key: runs written out and merged, by each sorter
set system parameters 'index_build_buffer_size=256K';
set system parameters 'index_sort_method=compare';
create unique index u_k on pa (k);
insert into sig select 'k', '256K compare', 'pa', count (*), sum (mod (cast (r as bigint) * id, 1000003)) from (select rownum as r, id from pa where k >= 0 using index u_k) x;
insert into sig select 'k', '256K compare', 'ch', count (*), sum (mod (cast (r as bigint) * id, 1000003)) from (select rownum as r, id from ch where k >= 0 using index u_k) x;
insert into sig select 'k', '256K compare', 'gc', count (*), sum (mod (cast (r as bigint) * id, 1000003)) from (select rownum as r, id from gc where k >= 0 using index u_k) x;
select count (*) from all pa where k >= 0 using index u_k;
drop index u_k on pa;
set system parameters 'index_sort_method=radix';
create unique index u_k on pa (k);
insert into sig select 'k', '256K radix', 'pa', count (*), sum (mod (cast (r as bigint) * id, 1000003)) from (select rownum as r, id from pa where k >= 0 using index u_k) x;
insert into sig select 'k', '256K radix', 'ch', count (*), sum (mod (cast (r as bigint) * id, 1000003)) from (select rownum as r, id from ch where k >= 0 using index u_k) x;
insert into sig select 'k', '256K radix', 'gc', count (*), sum (mod (cast (r as bigint) * id, 1000003)) from (select rownum as r, id from gc where k >= 0 using index u_k) x;
select count (*) from all pa where k >= 0 using index u_k;
drop index u_k on pa;

-- VARCHAR key, by each sorter
set system parameters 'index_sort_method=compare';
create unique index u_s on pa (s);
insert into sig select 's', '256K compare', 'pa', count (*), sum (mod (cast (r as bigint) * id, 1000003)) from (select rownum as r, id from pa where s >= '' using index u_s) x;
insert into sig select 's', '256K compare', 'ch', count (*), sum (mod (cast (r as bigint) * id, 1000003)) from (select rownum as r, id from ch where s >= '' using index u_s) x;
insert into sig select 's', '256K compare', 'gc', count (*), sum (mod (cast (r as bigint) * id, 1000003)) from (select rownum as r, id from gc where s >= '' using index u_s) x;
select count (*) from all pa where s >= '' using index u_s;
drop index u_s on pa;
set system parameters 'index_sort_method=radix';
create unique index u_s on pa (s);
insert into sig select 's', '256K radix', 'pa', count (*), sum (mod (cast (r as bigint) * id, 1000003)) from (select rownum as r, id from pa where s >= '' using index u_s) x;
insert into sig select 's', '256K radix', 'ch', count (*), sum (mod (cast (r as bigint) * id, 1000003)) from (select rownum as r, id from ch where s >= '' using index u_s) x;
insert into sig select 's', '256K radix', 'gc', count (*), sum (mod (cast (r as bigint) * id, 1000003)) from (select rownum as r, id from gc where s >= '' using index u_s) x;
select count (*) from all pa where s >= '' using index u_s;
drop index u_s on pa;
set system parameters 'index_sort_method=DEFAULT';

-- every build gives each class the rows of the heap in the same order: one line a build and a class, which
-- names the build and the class that differ
select s.tag, s.cfg, s.cls, s.cnt, case when s.sg = h.sg then 'same' else 'differs' end as vs_heap
  from sig s, sig h
  where h.tag = s.tag and h.cls = s.cls and h.cfg = 'heap' and s.cfg <> 'heap'
  order by s.tag, s.cfg, s.cls;

evaluate 'Case 2: a key that two classes share, or that repeats in one subclass, fails the build and leaves no index';
update gc set k = 3 where id = 240000;
create unique index u_k on pa (k);
alter table pa add constraint pk_pa primary key (k);
update gc set k = 5 where id = 240000;
create unique index u_k on pa (k);
select count (*) from db_index where class_name in ('pa', 'ch', 'gc');
update gc set k = 120002 where id = 240000;

evaluate 'Case 3: a lookup through the primary key of the hierarchy finds a row only through its own class';
alter table pa add constraint pk_pa primary key (k);
select 'pa' as cls, count (*) from pa where k in (3, 4, 5) using index pk_pa
union all select 'ch', count (*) from ch where k in (3, 4, 5) using index pk_pa
union all select 'gc', count (*) from gc where k in (3, 4, 5) using index pk_pa
union all select 'all', count (*) from all pa where k in (3, 4, 5) using index pk_pa
order by 1;
select id, k from ch where k between 100 and 110 using index pk_pa order by k;
select id, k from all pa where k between 100 and 110 using index pk_pa order by k;

evaluate 'Case 4: the built entries answer for their class: a key of another class is taken, a removed one is free';
insert into ch (id, k, s, p, c) values (1, 3, 'x1', 'p', 0);
insert into pa (id, k, s, p) values (2, 5, 'x2', 'p');
update gc set k = 4 where k = 5;
delete from ch where k = 4;
insert into pa (id, k, s, p) values (3, 4, 'x3', 'p');
select 'pa' as cls, count (*) from pa where k >= 0 using index pk_pa
union all select 'ch', count (*) from ch where k >= 0 using index pk_pa
union all select 'gc', count (*) from gc where k >= 0 using index pk_pa
order by 1;
alter table pa drop primary key;
set system parameters 'index_build_buffer_size=DEFAULT';

drop table gc;
drop table ch;
drop table pa;
drop table sig;

-- a top class with no row: every sort record is of a subclass
evaluate 'Case 5: a top class with no row builds the primary key of its subclasses, each row under its class';
drop table if exists e2;
drop table if exists e1;
drop table if exists e0;
create table e0 (id int not null, k int not null);
create table e1 under e0 (c int);
create table e2 under e0 (d int);
insert into e1 select n, n * 2, n from (select rownum as n from db_class a, db_class b, db_class c limit 5000) x;
insert into e2 select n + 10000, n * 2 + 1, n from (select rownum as n from db_class a, db_class b, db_class c limit 5000) x;
set system parameters 'index_build_buffer_size=64K';
alter table e0 add constraint pk_e0 primary key (k);
set system parameters 'index_build_buffer_size=DEFAULT';
select 'e0' as cls, count (*), min (k), max (k) from e0 where k >= 0 using index pk_e0
union all select 'e1', count (*), min (k), max (k) from e1 where k >= 0 using index pk_e0
union all select 'e2', count (*), min (k), max (k) from e2 where k >= 0 using index pk_e0
union all select 'all', count (*), min (k), max (k) from all e0 where k >= 0 using index pk_e0
order by 1;
insert into e0 values (1, 2);
insert into e0 values (1, 20001);
select count (*) from all e0 where k >= 0 using index pk_e0;
drop table e2;
drop table e1;
drop table e0;

-- keys longer than a page in a subclass: the record is kept outside the run and still carries its class.
-- A long key is a run of SHA-512 digests, which the string compression cannot shrink below a page.
evaluate 'Case 6: keys longer than a page in a subclass and in the top class keep the class of their row';
drop table if exists l1;
drop table if exists l0;
drop table if exists nums;
create table l0 (id int not null, s varchar(20000) collate utf8_bin);
create table l1 under l0 (c int);
create table nums (i int);
insert into nums select rownum from db_class a, db_class b limit 140;
insert into l0 select n, concat ('a', lpad (n * 2, 5, '0')) from (select rownum as n from db_class a, db_class b, db_class c limit 2000) x;
insert into l1 select n + 10000, concat ('a', lpad (n * 2 + 1, 5, '0')), n from (select rownum as n from db_class a, db_class b, db_class c limit 2000) x;
set system parameters 'group_concat_max_len=40000';
update l1 set s = concat (s, substr ((select group_concat (sha2 (l1.id * 1000 + i, 512) order by 1 separator '') from nums), 1, 16994)) where mod (c, 100) = 0;
update l0 set s = concat (s, substr ((select group_concat (sha2 (l0.id * 1000 + i, 512) order by 1 separator '') from nums), 1, 16994)) where mod (id, 500) = 0;
set system parameters 'group_concat_max_len=DEFAULT';
set system parameters 'index_build_buffer_size=256K';
create unique index u_ls on l0 (s);
set system parameters 'index_build_buffer_size=DEFAULT';
select 'l0' as cls, count (*), sum (case when length (s) > 16000 then 1 else 0 end) as nlong from l0 where s >= '' using index u_ls
union all select 'l1', count (*), sum (case when length (s) > 16000 then 1 else 0 end) from l1 where s >= '' using index u_ls
union all select 'all', count (*), sum (case when length (s) > 16000 then 1 else 0 end) from all l0 where s >= '' using index u_ls
order by 1;
select count (*) from (select rownum as r, id from l1 where s >= '' using index u_ls) x, (select rownum as r, id from (select id from l1 where s >= '' using index none order by s) y) z where x.r = z.r and x.id <> z.id;
drop table l1;
drop table l0;
drop table nums;
