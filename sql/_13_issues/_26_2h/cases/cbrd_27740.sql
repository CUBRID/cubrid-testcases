/**
 *  This test case verifies CBRD-27740: a multi-table DELETE with a host variable left the rows of a target table
 *  that the WHERE clause does not reference when its plan was replaced
 *
 *  Preparing the DELETE of ta and tb with a host variable on ta.cb splits off a DELETE of tb, the target table that
 *  the WHERE clause does not reference. Two ways of replacing the plan lost that split-off DELETE, so tb kept its rows.
 *  Preparing the statement again split it a second time and overwrote the list of split-off DELETEs with an empty
 *  one. The first execution prepares again because it peeks the bind value, since ta.cb has a histogram. Switching
 *  to a remembered bind variant freed the plans of the split-off DELETEs together with the parent plan.
 *
 *  The cases run the DELETE through SQL-level PREPARE and EXECUTE and through the bind lines of CTP. CTP prepares
 *  each bound statement again, so these cases take the preparing-again path. Switching to a remembered variant needs
 *  one statement executed again and is covered by the shell case cbrd_27740 of cubrid-testcases-private-ex.
 *
 *  Coverage:
 *    Case 1:  the first execution of a DELETE prepared without a value deletes the ta row and all rows of tb
 *    Case 2:  a second execution of the same prepared DELETE deletes all rows of tb again
 *    Case 3:  two targets that the WHERE clause does not reference, tb and td, both lose all their rows
 *    Case 4:  with BIND_SENSITIVE, a one-row value, a 5,000-row value and a one-row value again each empty tb
 *    Case 5:  the DELETE bound by CTP with one-row values around a 5,000-row value empties tb each time
 *    Case 6:  control - a literal instead of a host variable empties tb
 *    Case 7:  control - a DELETE whose targets the WHERE clause all references splits nothing and leaves tb
 *    Case 8:  control - a join that matches nothing deletes nothing from tb
 */

-- ta has 10,000 rows: cb is 1 in 9 of every 10 rows and equals ca in the rest. tc holds every even ca and
-- every ca that ends in 9, so cb = 19 joins one row and cb = 1 joins 5,000. The full-scan statistics give ta.cb
-- a histogram. Every case loads the same data, and the cases below re-create the tables because their DELETEs
-- remove rows and drop/create restores them faster than deleting ta.
evaluate 'Case 1: first execution of a DELETE prepared without a value; result = tb=0, ta_cb19=0';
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

evaluate 'Case 2: second execution of the same prepared DELETE; result = tb_first=0, tb_second=0';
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

evaluate 'Case 3: two targets outside the WHERE clause, tb and td; result = tb=0, td=0';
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

evaluate 'Case 4: BIND_SENSITIVE with values 19, 1, 29; result = tb_19=0, tb_1=0, ta_cb1=4000, tb_29=0';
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

evaluate 'Case 5: DELETE bound by CTP with values 19, 1, 29, 39, 49, 59; result = tb_19 to tb_59 all 0';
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

evaluate 'Case 6: control, a literal instead of a host variable; result = tb=0';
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

evaluate 'Case 7: control, a DELETE that splits nothing; result = tc_19=0, tb=10';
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

evaluate 'Case 8: control, a join that matches nothing; result = tb=10';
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
