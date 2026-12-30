/**
 *  This test case verifies CBRD-29571: a CASE with a result that folds to NULL at compile time had another type inside
 *  a derived table than outside
 *
 *  A derived table is typed once without folding, and the results of the CASE were cast to their common type then:
 *  VARCHAR for a SUBSTR and a CHAR column. The SUBSTR folds to NULL afterwards, but the cast of the column stayed, so
 *  the CASE was a VARCHAR in the derived table and a CHAR at the top level. A comparison with a CHAR column was false
 *  for every row in the derived table. Each case runs a query at the top level and then inside a derived table, and
 *  the two must give the same answer.
 *
 *  Coverage:
 *    Case 1:  the CASE compared with a CHAR column by an equality and by an IN list
 *    Case 2:  the folded result as the first THEN, a later THEN and the ELSE of a CASE with several WHEN, and DECODE
 *    Case 3:  the type of the CASE in a derived table and in a CTE
 *    Case 4:  the CASE as a column of a derived table with ROWNUM or LIMIT, compared outside, and a paging wrapper
 *    Case 5:  a CASE without a folded result gives what it gave before
 */

drop table if exists a78, b78;
create table a78 (c char (12));
create table b78 (c char (5), i int);
insert into a78 values ('x'), ('');
insert into b78 values ('x', 1), ('', 2);

evaluate 'Case 1: the CASE compared with a CHAR column by an equality and by an IN list; result = 2 in all four';
select count (*) n from a78, b78 where a78.c = (case b78.c when 'qq' then substr ('12', 100, 100) else b78.c end);
select count (*) n from (select 1 z from a78, b78 where a78.c = (case b78.c when 'qq' then substr ('12', 100, 100) else b78.c end)) x;
select count (*) n from a78, b78 where a78.c in ((case b78.c when 'qq' then substr ('12', 100, 100) else b78.c end));
select count (*) n from (select 1 z from a78, b78 where a78.c in ((case b78.c when 'qq' then substr ('12', 100, 100) else b78.c end))) x;

evaluate 'Case 2: the folded result as the first THEN, a later THEN and the ELSE, and DECODE; result = each pair gives the same count';
select count (*) n from a78, b78 where a78.c = (case b78.i when 9 then substr ('12', 100, 100) when 1 then b78.c else b78.c end);
select count (*) n from (select 1 z from a78, b78 where a78.c = (case b78.i when 9 then substr ('12', 100, 100) when 1 then b78.c else b78.c end)) x;
select count (*) n from a78, b78 where a78.c = (case b78.i when 1 then b78.c when 9 then substr ('12', 100, 100) else b78.c end);
select count (*) n from (select 1 z from a78, b78 where a78.c = (case b78.i when 1 then b78.c when 9 then substr ('12', 100, 100) else b78.c end)) x;
select count (*) n from a78, b78 where a78.c = (case b78.i when 1 then b78.c when 2 then b78.c else substr ('12', 100, 100) end);
select count (*) n from (select 1 z from a78, b78 where a78.c = (case b78.i when 1 then b78.c when 2 then b78.c else substr ('12', 100, 100) end)) x;
select count (*) n from a78, b78 where a78.c = decode (b78.i, 9, substr ('12', 100, 100), b78.c);
select count (*) n from (select 1 z from a78, b78 where a78.c = decode (b78.i, 9, substr ('12', 100, 100), b78.c)) x;

evaluate 'Case 3: the type of the CASE in a derived table and in a CTE; result = character (5) in all three';
select distinct typeof (case b78.c when 'qq' then substr ('12', 100, 100) else b78.c end) t from b78;
select distinct t from (select typeof (case b78.c when 'qq' then substr ('12', 100, 100) else b78.c end) t from b78) x;
with w as (select typeof (case b78.c when 'qq' then substr ('12', 100, 100) else b78.c end) t from b78) select distinct t from w;

evaluate 'Case 4: the CASE as a column of a derived table with ROWNUM or LIMIT, compared outside, and a paging wrapper; result = 2 in all three';
select count (*) n from (select case b78.c when 'qq' then substr ('12', 100, 100) else b78.c end vc, rownum rn from b78) x, a78 where x.vc = a78.c;
select count (*) n from (select case b78.c when 'qq' then substr ('12', 100, 100) else b78.c end vc from b78 order by b78.i limit 10) x, a78 where x.vc = a78.c;
select count (*) n from (select q.*, rownum rn from (select b78.c from b78, a78 where a78.c = (case b78.c when 'qq' then substr ('12', 100, 100) else b78.c end)) q) p where rn <= 10;

evaluate 'Case 5: a CASE without a folded result gives what it gave before; result = 2, 2, then the same VARCHAR type twice';
select count (*) n from a78, b78 where a78.c = (case b78.i when 1 then b78.c else b78.c end);
select count (*) n from (select 1 z from a78, b78 where a78.c = (case b78.i when 1 then b78.c else b78.c end)) x;
select distinct typeof (case b78.i when 1 then b78.c else cast (b78.c as varchar (5)) end) t from b78;
select distinct t from (select typeof (case b78.i when 1 then b78.c else cast (b78.c as varchar (5)) end) t from b78) x;

drop table a78, b78;
