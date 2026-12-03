-- CBRD-27740: a multi-table DELETE with a host variable left the rows of a target table that the WHERE clause
-- does not reference (tb below) when its plan was replaced
--
-- Preparing 'DELETE ta, tb FROM ta, tc, tb WHERE ... AND ta.cb = ?' splits off 'DELETE FROM tb'. Two ways of
-- replacing the plan lost that split-off DELETE, so it was neither prepared again nor executed:
--   - preparing again (the first execution peeks the bind value, since ta.cb has a histogram): a second split
--     overwrote the list of split-off DELETEs with an empty one
--   - switching to a remembered bind variant: freeing the parent plan also freed the plans of the split-off DELETEs
-- Every case expects the matching ta row and all rows of tb (and td) deleted: 11 rows affected, tb empty.
--
-- Covers:
--   - TC-1-01 first execution of a DELETE prepared without a value
--   - TC-1-02 second execution of the same prepared statement
--   - TC-1-03 two targets the WHERE clause does not reference (tb, td)
--   - TC-1-04 BIND_SENSITIVE with a one-row value, a 5,000-row value and a one-row value again
--   - TC-2-03 the same statement bound by the driver with one-row values around a 5,000-row value
--     (CTP prepares every line again, so this takes the preparing-again path; switching to a remembered variant
--     needs one statement executed again and is covered by the shell case of cubrid-testcases-private-ex)
--   - controls: TC-3-02 literal instead of a host variable, TC-3-03 a DELETE that splits nothing,
--     TC-3-05 a join that matches nothing deletes nothing from tb
--
-- Each case re-creates the tables: its DELETEs remove rows, and drop/create restores them faster than deleting ta.

-- TC-1-01
drop table if exists ta, tb, tc, td;
create table ta (ca int, cb int);
create table tb (ca int);
create table tc (ca int);
create table td (ca int);
create index i_ta_cb on ta (cb);
create index i_ta_ca on ta (ca);
create index i_tc_ca on tc (ca);
insert into ta (ca, cb)
  with recursive
    cte1 (n) as (select 1 union all select n + 1 from cte1 where n < 100),
    cte2 (n) as (select 1 union all select n + 1 from cte2 where n < 100)
  select (cte1.n - 1) * 100 + cte2.n, case when mod ((cte1.n - 1) * 100 + cte2.n, 10) < 9 then 1 else (cte1.n - 1) * 100 + cte2.n end
    from cte1, cte2;
insert into tc select ca from ta where mod (ca, 2) = 0 or mod (ca, 10) = 9;
insert into tb (ca) with recursive cte (n) as (select 1 union all select n + 1 from cte where n < 10) select n from cte;
insert into td (ca) with recursive cte (n) as (select 1 union all select n + 1 from cte where n < 7) select n from cte;
update statistics on ta, tb, tc, td with fullscan;
prepare s from 'delete ta, tb from ta, tc, tb where ta.ca = tc.ca and ta.cb = ?';
execute s using 19;
select 'tb=' || count(*) from tb;
select 'ta_cb19=' || count(*) from ta where cb = 19;
deallocate prepare s;

-- TC-1-02
drop table if exists ta, tb, tc, td;
create table ta (ca int, cb int);
create table tb (ca int);
create table tc (ca int);
create table td (ca int);
create index i_ta_cb on ta (cb);
create index i_ta_ca on ta (ca);
create index i_tc_ca on tc (ca);
insert into ta (ca, cb)
  with recursive
    cte1 (n) as (select 1 union all select n + 1 from cte1 where n < 100),
    cte2 (n) as (select 1 union all select n + 1 from cte2 where n < 100)
  select (cte1.n - 1) * 100 + cte2.n, case when mod ((cte1.n - 1) * 100 + cte2.n, 10) < 9 then 1 else (cte1.n - 1) * 100 + cte2.n end
    from cte1, cte2;
insert into tc select ca from ta where mod (ca, 2) = 0 or mod (ca, 10) = 9;
insert into tb (ca) with recursive cte (n) as (select 1 union all select n + 1 from cte where n < 10) select n from cte;
insert into td (ca) with recursive cte (n) as (select 1 union all select n + 1 from cte where n < 7) select n from cte;
update statistics on ta, tb, tc, td with fullscan;
prepare s from 'delete ta, tb from ta, tc, tb where ta.ca = tc.ca and ta.cb = ?';
execute s using 19;
select 'tb_first=' || count(*) from tb;
insert into tb (ca) with recursive cte (n) as (select 1 union all select n + 1 from cte where n < 10) select n from cte;
execute s using 29;
select 'tb_second=' || count(*) from tb;
deallocate prepare s;

-- TC-1-03
drop table if exists ta, tb, tc, td;
create table ta (ca int, cb int);
create table tb (ca int);
create table tc (ca int);
create table td (ca int);
create index i_ta_cb on ta (cb);
create index i_ta_ca on ta (ca);
create index i_tc_ca on tc (ca);
insert into ta (ca, cb)
  with recursive
    cte1 (n) as (select 1 union all select n + 1 from cte1 where n < 100),
    cte2 (n) as (select 1 union all select n + 1 from cte2 where n < 100)
  select (cte1.n - 1) * 100 + cte2.n, case when mod ((cte1.n - 1) * 100 + cte2.n, 10) < 9 then 1 else (cte1.n - 1) * 100 + cte2.n end
    from cte1, cte2;
insert into tc select ca from ta where mod (ca, 2) = 0 or mod (ca, 10) = 9;
insert into tb (ca) with recursive cte (n) as (select 1 union all select n + 1 from cte where n < 10) select n from cte;
insert into td (ca) with recursive cte (n) as (select 1 union all select n + 1 from cte where n < 7) select n from cte;
update statistics on ta, tb, tc, td with fullscan;
prepare s from 'delete ta, tb, td from ta, tc, tb, td where ta.ca = tc.ca and ta.cb = ?';
execute s using 19;
select 'tb=' || count(*) from tb;
select 'td=' || count(*) from td;
deallocate prepare s;

-- TC-1-04
drop table if exists ta, tb, tc, td;
create table ta (ca int, cb int);
create table tb (ca int);
create table tc (ca int);
create table td (ca int);
create index i_ta_cb on ta (cb);
create index i_ta_ca on ta (ca);
create index i_tc_ca on tc (ca);
insert into ta (ca, cb)
  with recursive
    cte1 (n) as (select 1 union all select n + 1 from cte1 where n < 100),
    cte2 (n) as (select 1 union all select n + 1 from cte2 where n < 100)
  select (cte1.n - 1) * 100 + cte2.n, case when mod ((cte1.n - 1) * 100 + cte2.n, 10) < 9 then 1 else (cte1.n - 1) * 100 + cte2.n end
    from cte1, cte2;
insert into tc select ca from ta where mod (ca, 2) = 0 or mod (ca, 10) = 9;
insert into tb (ca) with recursive cte (n) as (select 1 union all select n + 1 from cte where n < 10) select n from cte;
insert into td (ca) with recursive cte (n) as (select 1 union all select n + 1 from cte where n < 7) select n from cte;
update statistics on ta, tb, tc, td with fullscan;
prepare s from 'delete /*+ BIND_SENSITIVE */ ta, tb from ta, tc, tb where ta.ca = tc.ca and ta.cb = ?';
execute s using 19;
select 'tb_19=' || count(*) from tb;
insert into tb (ca) with recursive cte (n) as (select 1 union all select n + 1 from cte where n < 10) select n from cte;
execute s using 1;
select 'tb_1=' || count(*) from tb;
select 'ta_cb1=' || count(*) from ta where cb = 1;
insert into tb (ca) with recursive cte (n) as (select 1 union all select n + 1 from cte where n < 10) select n from cte;
execute s using 29;
select 'tb_29=' || count(*) from tb;
deallocate prepare s;

-- TC-2-03
drop table if exists ta, tb, tc, td;
create table ta (ca int, cb int);
create table tb (ca int);
create table tc (ca int);
create table td (ca int);
create index i_ta_cb on ta (cb);
create index i_ta_ca on ta (ca);
create index i_tc_ca on tc (ca);
insert into ta (ca, cb)
  with recursive
    cte1 (n) as (select 1 union all select n + 1 from cte1 where n < 100),
    cte2 (n) as (select 1 union all select n + 1 from cte2 where n < 100)
  select (cte1.n - 1) * 100 + cte2.n, case when mod ((cte1.n - 1) * 100 + cte2.n, 10) < 9 then 1 else (cte1.n - 1) * 100 + cte2.n end
    from cte1, cte2;
insert into tc select ca from ta where mod (ca, 2) = 0 or mod (ca, 10) = 9;
insert into tb (ca) with recursive cte (n) as (select 1 union all select n + 1 from cte where n < 10) select n from cte;
insert into td (ca) with recursive cte (n) as (select 1 union all select n + 1 from cte where n < 7) select n from cte;
update statistics on ta, tb, tc, td with fullscan;
$integer,$19;
delete ta, tb from ta, tc, tb where ta.ca = tc.ca and ta.cb = ?;
select 'tb_19=' || count(*) from tb;
insert into tb (ca) with recursive cte (n) as (select 1 union all select n + 1 from cte where n < 10) select n from cte;
$integer,$1;
delete ta, tb from ta, tc, tb where ta.ca = tc.ca and ta.cb = ?;
select 'tb_1=' || count(*) from tb;
insert into tb (ca) with recursive cte (n) as (select 1 union all select n + 1 from cte where n < 10) select n from cte;
$integer,$29;
delete ta, tb from ta, tc, tb where ta.ca = tc.ca and ta.cb = ?;
select 'tb_29=' || count(*) from tb;
insert into tb (ca) with recursive cte (n) as (select 1 union all select n + 1 from cte where n < 10) select n from cte;
$integer,$39;
delete ta, tb from ta, tc, tb where ta.ca = tc.ca and ta.cb = ?;
select 'tb_39=' || count(*) from tb;
insert into tb (ca) with recursive cte (n) as (select 1 union all select n + 1 from cte where n < 10) select n from cte;
$integer,$49;
delete ta, tb from ta, tc, tb where ta.ca = tc.ca and ta.cb = ?;
select 'tb_49=' || count(*) from tb;
insert into tb (ca) with recursive cte (n) as (select 1 union all select n + 1 from cte where n < 10) select n from cte;
$integer,$59;
delete ta, tb from ta, tc, tb where ta.ca = tc.ca and ta.cb = ?;
select 'tb_59=' || count(*) from tb;
insert into tb (ca) with recursive cte (n) as (select 1 union all select n + 1 from cte where n < 10) select n from cte;

-- TC-3-02
drop table if exists ta, tb, tc, td;
create table ta (ca int, cb int);
create table tb (ca int);
create table tc (ca int);
create table td (ca int);
create index i_ta_cb on ta (cb);
create index i_ta_ca on ta (ca);
create index i_tc_ca on tc (ca);
insert into ta (ca, cb)
  with recursive
    cte1 (n) as (select 1 union all select n + 1 from cte1 where n < 100),
    cte2 (n) as (select 1 union all select n + 1 from cte2 where n < 100)
  select (cte1.n - 1) * 100 + cte2.n, case when mod ((cte1.n - 1) * 100 + cte2.n, 10) < 9 then 1 else (cte1.n - 1) * 100 + cte2.n end
    from cte1, cte2;
insert into tc select ca from ta where mod (ca, 2) = 0 or mod (ca, 10) = 9;
insert into tb (ca) with recursive cte (n) as (select 1 union all select n + 1 from cte where n < 10) select n from cte;
insert into td (ca) with recursive cte (n) as (select 1 union all select n + 1 from cte where n < 7) select n from cte;
update statistics on ta, tb, tc, td with fullscan;
delete ta, tb from ta, tc, tb where ta.ca = tc.ca and ta.cb = 19;
select 'tb=' || count(*) from tb;

-- TC-3-03
drop table if exists ta, tb, tc, td;
create table ta (ca int, cb int);
create table tb (ca int);
create table tc (ca int);
create table td (ca int);
create index i_ta_cb on ta (cb);
create index i_ta_ca on ta (ca);
create index i_tc_ca on tc (ca);
insert into ta (ca, cb)
  with recursive
    cte1 (n) as (select 1 union all select n + 1 from cte1 where n < 100),
    cte2 (n) as (select 1 union all select n + 1 from cte2 where n < 100)
  select (cte1.n - 1) * 100 + cte2.n, case when mod ((cte1.n - 1) * 100 + cte2.n, 10) < 9 then 1 else (cte1.n - 1) * 100 + cte2.n end
    from cte1, cte2;
insert into tc select ca from ta where mod (ca, 2) = 0 or mod (ca, 10) = 9;
insert into tb (ca) with recursive cte (n) as (select 1 union all select n + 1 from cte where n < 10) select n from cte;
insert into td (ca) with recursive cte (n) as (select 1 union all select n + 1 from cte where n < 7) select n from cte;
update statistics on ta, tb, tc, td with fullscan;
prepare s from 'delete ta, tc from ta, tc where ta.ca = tc.ca and ta.cb = ?';
execute s using 19;
select 'tc_19=' || count(*) from tc where ca = 19;
select 'tb=' || count(*) from tb;
deallocate prepare s;

-- TC-3-05
drop table if exists ta, tb, tc, td;
create table ta (ca int, cb int);
create table tb (ca int);
create table tc (ca int);
create table td (ca int);
create index i_ta_cb on ta (cb);
create index i_ta_ca on ta (ca);
create index i_tc_ca on tc (ca);
insert into ta (ca, cb)
  with recursive
    cte1 (n) as (select 1 union all select n + 1 from cte1 where n < 100),
    cte2 (n) as (select 1 union all select n + 1 from cte2 where n < 100)
  select (cte1.n - 1) * 100 + cte2.n, case when mod ((cte1.n - 1) * 100 + cte2.n, 10) < 9 then 1 else (cte1.n - 1) * 100 + cte2.n end
    from cte1, cte2;
insert into tc select ca from ta where mod (ca, 2) = 0 or mod (ca, 10) = 9;
insert into tb (ca) with recursive cte (n) as (select 1 union all select n + 1 from cte where n < 10) select n from cte;
insert into td (ca) with recursive cte (n) as (select 1 union all select n + 1 from cte where n < 7) select n from cte;
update statistics on ta, tb, tc, td with fullscan;
delete ta, tb from ta, tc, tb where ta.ca = tc.ca and ta.cb = 123456;
select 'tb=' || count(*) from tb;

drop table if exists ta, tb, tc, td;
