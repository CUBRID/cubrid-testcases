/**
 *  This test case verifies CBRD-28246: a LEFT JOIN whose ON compares a ci-collation column with a string constant
 *  column of a view or derived table on the NULL-supplying side never finishes compiling
 *
 *  For a term attr = derived.col whose column is a constant, qo_reduce_equality_terms() added a copy of the term and
 *  scanned the terms again, expecting the copy to become attr = const. When the column of ra is utf8_en_ci and the
 *  constant has the collation of the database, the term holds the constant column in a cast to utf8_en_ci, the
 *  substitution does not enter that cast, and every new scan added one more copy - the compile never ended and the
 *  memory of the client grew. The fix does not reduce such a term: it stays a join term. Each case runs its
 *  statements and prints their rows, so a statement that loops again fails the run. In the rows, AB of ra matches
 *  the constant ab under utf8_en_ci.
 *
 *  Coverage:
 *    Case 1:  a view with a literal constant column, LEFT JOIN with and without a WHERE clause
 *    Case 2:  derived tables whose column is TRIM of an empty string, a concatenation with an empty string or a
 *             CAST of an empty string, also with NO_MERGE and with one more ON term
 *    Case 3:  RIGHT OUTER JOIN in both directions
 *    Case 4:  other forms of the term - IN with one element, an explicit cast to utf8_en_ci, and the constant
 *             column compared with a column of its own collation and with the ci column in one ON
 *    Case 5:  control - a column of the same collation as the constant: the term is still reduced, and the plan
 *             shows the term on t1.c2 that the reduction adds
 *    Case 6:  UPDATE with the LEFT JOIN sets c2 to ab on the rows that match under utf8_en_ci and to NULL on
 *             the others
 *
 *  Case 5 runs its query twice: first for the rows, then with the recompile hint for the plan. A plan prints only
 *  when the statement is compiled, and the hint is not part of the statement text that the plan cache is keyed on,
 *  so without it the second run would reuse the plan that the first run cached and print no plan. The hint makes
 *  the query compile on every run, so the answer always holds its plan.
 */

drop table if exists ra, rb;
drop view if exists rv;

-- ra.c1 is utf8_en_ci, while ra.c2 and the constants of rv and of the derived tables have the collation of the database
create table ra (id int primary key, c1 varchar(8) collate utf8_en_ci, c2 varchar(8));
create table rb (id int, c0 varchar(20));
insert into ra values (1, 'ab', ''), (2, 'x', 'a'), (3, 'AB', 'ab'), (4, '', null);
insert into rb values (1, 'q');
create view rv as select 'ab' x1 from rb;

evaluate 'Case 1: a view with a literal constant column, LEFT JOIN with and without a WHERE clause';
select t1.id, t2.x1 from ra t1 left join rv t2 on t1.c1 = t2.x1 order by 1;
select t1.id, t2.x1 from ra t1 left join rv t2 on t1.c1 = t2.x1 where t1.id > 0 order by 1;

evaluate 'Case 2: derived tables with constant expressions, also with NO_MERGE and one more ON term';
select t1.id, d.x from ra t1 left join (select trim('') x from rb) d on t1.c1 = d.x order by 1;
select t1.id, d.x from ra t1 left join (select 'a' || '' x from rb) d on t1.c1 = d.x order by 1;
select t1.id, d.x from ra t1 left join (select cast('' as varchar(5)) x from rb) d on t1.c1 = d.x order by 1;
select t1.id, d.x from ra t1 left join (select /*+ NO_MERGE */ trim('') x from rb) d on t1.c1 = d.x order by 1;
select t1.id, d.x from ra t1 left join (select trim('') x from rb) d on t1.c1 = d.x and t1.id = 4 order by 1;

evaluate 'Case 3: RIGHT OUTER JOIN in both directions';
select t1.id, d.x from (select trim('') x from rb) d right join ra t1 on t1.c1 = d.x order by 1;
select t1.id, d.x from ra t1 right join (select trim('') x from rb) d on t1.c1 = d.x order by 1;

evaluate 'Case 4: other forms of the term - IN, an explicit cast to utf8_en_ci, two terms on one constant column';
select t1.id, t2.x1 from ra t1 left join rv t2 on t1.c1 in (t2.x1) order by 1;
select t1.id, t2.x1 from ra t1 left join rv t2 on t1.c1 = cast(t2.x1 as varchar(10) collate utf8_en_ci) order by 1;
select t1.id, t2.x1 from ra t1 left join rv t2 on t1.c2 = t2.x1 and t1.c1 = t2.x1 order by 1;

evaluate 'Case 5: control - same collation, the term is still reduced and the plan shows the added term';
select t1.id, t2.x1 from ra t1 left join rv t2 on t1.c2 = t2.x1 order by 1;
-- the same query again for its plan: the header says why it needs the recompile hint
--@queryplan
select /*+ recompile */ t1.id, t2.x1 from ra t1 left join rv t2 on t1.c2 = t2.x1 order by 1;

evaluate 'Case 6: UPDATE with the LEFT JOIN sets c2 to ab on the rows that match under utf8_en_ci and to NULL on the others';
update ra t1 left join rv t2 on t1.c1 = t2.x1 set t1.c2 = t2.x1;
select id, c1, c2 from ra order by 1;

drop view rv;
drop table ra, rb;
