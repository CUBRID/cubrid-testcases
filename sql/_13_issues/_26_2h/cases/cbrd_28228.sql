/**
 *  This test case verifies CBRD-28228: a view over a set operation folded to a later operand takes the column names
 *  of that operand, not of the first one
 *
 *  A set operation names its columns after its first operand. When the first operand is constantly empty the set
 *  operation folds to the later operand, and what read the names after the fold took those of the later operand:
 *  a view, and the titles of a statement or the columns of a table made from one whose first operand selects "*".
 *  The fix names the columns of the later operand after the first operand when it folds.
 *
 *  Coverage:
 *    Case 1:  a view whose later operand does not name its column: column x, 3 rows
 *    Case 2:  a view whose later operand names its column otherwise: column x, 3 rows
 *    Case 3:  a view whose later operand selects unnamed expressions: columns x and k, 3 rows
 *    Case 4:  views over nested set operations, one folded twice: column x each
 *    Case 5:  the first operand selects "*": columns s and n for a view, a statement and a table made from it
 *    Case 6:  a view over a set operation with ORDER BY and LIMIT: column x, 2 rows
 *    Case 7:  CREATE OR REPLACE VIEW and ALTER VIEW: columns x2 and x4
 *    Case 8:  unchanged ones: operands with the same name, a fold to the first operand, UNION without ALL,
 *             a statement, a derived table and a CTE
 *    Case 9:  names the first operand gives otherwise: an unnamed expression names the column by its text, with or
 *             without ALL, the same name twice is refused as when the set operation is not folded, and VALUES as
 *             the later operand takes the name
 */
drop view if exists y1, y2, y3, y4, y5, y6, y7, y8, y9, y10, y11, y12, y13, y14, y15, y16;
drop table if exists ts, td, tc1;
create table ts (s varchar(10), n int);
insert into ts values ('a', 1);
create table td (s varchar(10), n int);
insert into td values ('b', 2), ('b', 2), ('c', 3);

evaluate 'Case 1: a view whose later operand does not name its column: column x, 3 rows';
create view y2 as (select s x from ts where 1 = 0) union all (select s from td);
desc y2;
select x from y2 order by 1;
show create view y2;

evaluate 'Case 2: a view whose later operand names its column otherwise: column x, 3 rows';
create view y4 as (select s x from ts where 1 = 0) union all (select s y from td);
desc y4;
select x from y4 order by 1;

evaluate 'Case 3: a view whose later operand selects unnamed expressions: columns x and k, 3 rows';
create view y6 as (select s x, n k from ts where 1 = 0) union all (select s || 'z', n + 1 from td);
desc y6;
select x, k from y6 order by 1;

evaluate 'Case 4: views over nested set operations, one folded twice: column x each';
create view y7 as (select s x from ts where 1 = 0) union all ((select s y from ts where 1 = 0) union all (select s z from td));
desc y7;
select x from y7 order by 1;
create view y8 as ((select s x from ts where 1 = 0) union all (select s y from td)) union all (select s z from td);
desc y8;
create view y9 as (select s x from ts where 1 = 0) union all ((select s y from td) union all (select s z from td));
desc y9;
select x from y9 order by 1;
create view y12 as ((select s x from ts where 1 = 0) union all ((select s y from td) union all (select s z from td))) union (select s w from ts where 1 = 0);
desc y12;
select x from y12 order by 1;

evaluate 'Case 5: the first operand selects "*": columns s and n for a view, a statement and a table made from it';
create view y10 as (select * from ts where 1 = 0) union all (select s a, n b from td);
desc y10;
select s, n from y10 order by 1;
(select * from ts where 1 = 0) union all (select s a, n b from td) order by 1;
create table tc1 as (select * from ts where 1 = 0) union all (select s a, n b from td);
desc tc1;

evaluate 'Case 6: a view over a set operation with ORDER BY and LIMIT: column x, 2 rows';
create view y11 as (select s x from ts where 1 = 0) union all (select s y from td) order by x desc limit 2;
desc y11;
select x from y11;

evaluate 'Case 7: CREATE OR REPLACE VIEW and ALTER VIEW: columns x2 and x4';
create or replace view y2 as (select s x2 from ts where 1 = 0) union all (select s from td);
desc y2;
alter view y4 as (select s x4 from ts where 1 = 0) union all (select s y from td);
desc y4;
select x4 from y4 order by 1;

evaluate 'Case 8: unchanged ones: same name, a fold to the first operand, UNION without ALL, a statement, a derived table and a CTE';
create view y1 as (select s from ts where 1 = 0) union all (select s from td);
desc y1;
show create view y1;
create view y3 as (select s x from ts) union all (select s y from td where 1 = 0);
desc y3;
create view y5 as (select s x from ts where 1 = 0) union (select s y from td);
desc y5;
select x from y5 order by 1;
(select s x from ts where 1 = 0) union all (select s from td) order by 1;
select x from (select s x from ts where 1 = 0 union all select s from td) d order by 1;
with c as ((select s x from ts where 1 = 0) union all (select s y from td)) select x from c order by 1;

evaluate 'Case 9: an unnamed expression names the column by its text, the same name twice is refused, VALUES takes the name';
create view y13 as (select n + 1 from ts where 1 = 0) union all (select n from td);
desc y13;
create view y14 as (select n + 1 from ts where 1 = 0) union (select n from td);
desc y14;
create view y15 as (select s, s from ts where 1 = 0) union all (select s, n from td);
create view y15 as (select s, s from ts) union all (select s, n from td);
create view y16 as (select n k from ts where 1 = 0) union all (values (5), (6));
desc y16;
select k from y16 order by 1;

drop view if exists y1, y2, y3, y4, y5, y6, y7, y8, y9, y10, y11, y12, y13, y14, y15, y16;
drop table if exists ts, td, tc1;
