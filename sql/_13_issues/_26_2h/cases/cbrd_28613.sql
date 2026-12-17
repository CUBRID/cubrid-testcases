/**
 *  This test case verifies CBRD-28613: DECODE with an untyped NULL literal as its first argument and a column as a
 *  search value gave the first result on every row
 *
 *  DECODE compares a NULL as a value, so DECODE (NULL, c0, 10, 30) is 10 on the rows where c0 is NULL and 30 on the
 *  others. Constant folding took the column as a NULL, as for a comparison where a NULL compares as unknown, and
 *  folded NULL = NULL to true. Each case prints the DECODE and the same DECODE with a typed NULL, which was right.
 *
 *  Coverage:
 *    Case 1: the issue - DECODE (NULL, c0, 10, 30) against DECODE (CAST (NULL AS INT), c0, 10, 30)
 *    Case 2: several search values, an expression of the column, string results
 *    Case 3: controls - a NULL search value, a column as the first argument, a constant first argument,
 *            a subquery that gives NULL, and the simple CASE, where NULL equals nothing
 *    Case 4: DECODE in the WHERE clause
 */

drop table if exists tdn;
create table tdn (id int, c0 int, s varchar (10));
insert into tdn values (1, 1, 'a'), (2, 5, null), (3, null, 'c'), (4, null, null);

evaluate 'Case 1: the issue - DECODE (NULL, c0, 10, 30) against DECODE (CAST (NULL AS INT), c0, 10, 30)';
select id, c0, decode (null, c0, 10, 30) d, decode (cast (null as int), c0, 10, 30) t from tdn order by id;

evaluate 'Case 2: several search values, an expression of the column, string results';
select id, decode (null, c0, 10, c0 + 1, 20, 30) d, decode (cast (null as int), c0, 10, c0 + 1, 20, 30) t from tdn order by id;
select id, decode (null, c0 + 1, 'x', 'y') d, decode (cast (null as int), c0 + 1, 'x', 'y') t from tdn order by id;
select id, decode (null, s, 'null s', s) d, decode (cast (null as varchar), s, 'null s', s) t from tdn order by id;

evaluate 'Case 3: controls - a NULL search value, a column first, a constant first, a subquery and the simple CASE';
select id, decode (null, null, 10, 30) a, decode (c0, null, 10, 30) b, decode (1, c0, 10, 30) c from tdn order by id;
select id, decode ((select null from db_root), c0, 10, 30) d from tdn order by id;
select id, case null when c0 then 10 else 30 end d from tdn order by id;

evaluate 'Case 4: DECODE in the WHERE clause';
select id from tdn where decode (null, c0, 1, 0) = 1 order by id;
select id from tdn where decode (null, s, 1, 0) = 0 order by id;

drop table tdn;
