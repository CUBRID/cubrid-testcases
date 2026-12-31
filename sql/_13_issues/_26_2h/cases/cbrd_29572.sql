/**
 *  This test case verifies CBRD-29572: an outer join whose ON clause reads only the inner table failed when it was
 *  ordered by a foreign key column of that table and had a LIMIT
 *
 *  The optimizer took the two tables for joined by the whole foreign key, because the only term between them was the
 *  dummy term of the outer join, which it skipped. The inner table then had only a SORT-LIMIT plan, which cannot be
 *  the inner of a nested loop join, and the query ended with an error that says the outer join could not be optimized.
 *  Each query of Case 1 to Case 4 is followed by the same query with the NO_SORT_LIMIT hint, and the two must give
 *  the same rows. The cases check the rows and not the plans.
 *  The select list reads the primary key of the outer table as a product with zero, so that the rows do not depend
 *  on which outer row comes first.
 *
 *  Coverage:
 *    Case 1:  LEFT OUTER JOIN, descending and ascending order
 *    Case 2:  a LIMIT with an offset
 *    Case 3:  RIGHT OUTER JOIN
 *    Case 4:  an ON clause that is only a constant, true and false
 *    Case 5:  an ON clause that reads both tables, and an inner join by the foreign key, give what they gave before
 *    Case 6:  the ordered table is on the side whose rows are all kept, LEFT and RIGHT OUTER JOIN. The plan still cuts
 *             that table by the LIMIT before the join, and the rows are the same as with the hint
 */

drop table if exists c, p;
create table p (c0 int primary key);
create table c (c0 int, c2 varchar (9), c3 int, foreign key (c3) references p (c0));
insert into p values (1), (2), (3);
insert into c values (10, 'a', 1), (20, 'b', 2), (30, null, null);

evaluate 'Case 1: LEFT OUTER JOIN, descending and ascending order; result = 2 2 twice, then 1 1 1 2 twice';
select c.c3, p.c0 * 0 z from p left outer join c on c.c2 like c.c2 order by c.c3 desc limit 2;
select /*+ NO_SORT_LIMIT */ c.c3, p.c0 * 0 z from p left outer join c on c.c2 like c.c2 order by c.c3 desc limit 2;
select c.c3, p.c0 * 0 z from p left outer join c on c.c2 like c.c2 order by c.c3 limit 4;
select /*+ NO_SORT_LIMIT */ c.c3, p.c0 * 0 z from p left outer join c on c.c2 like c.c2 order by c.c3 limit 4;

evaluate 'Case 2: a LIMIT with an offset; result = 2 2 1 twice';
select c.c3, p.c0 * 0 z from p left outer join c on c.c2 like c.c2 order by c.c3 desc limit 1, 3;
select /*+ NO_SORT_LIMIT */ c.c3, p.c0 * 0 z from p left outer join c on c.c2 like c.c2 order by c.c3 desc limit 1, 3;

evaluate 'Case 3: RIGHT OUTER JOIN; result = 2 2 1 twice';
select c.c3, p.c0 * 0 z from c right outer join p on c.c2 like c.c2 order by c.c3 desc limit 1, 3;
select /*+ NO_SORT_LIMIT */ c.c3, p.c0 * 0 z from c right outer join p on c.c2 like c.c2 order by c.c3 desc limit 1, 3;

evaluate 'Case 4: an ON clause that is only a constant, true and false; result = 2 2 twice, then null null twice';
select c.c3, p.c0 * 0 z from p left outer join c on 1 = 1 order by c.c3 desc limit 2;
select /*+ NO_SORT_LIMIT */ c.c3, p.c0 * 0 z from p left outer join c on 1 = 1 order by c.c3 desc limit 2;
select c.c3, p.c0 * 0 z from p left outer join c on 1 = 0 order by c.c3 desc limit 2;
select /*+ NO_SORT_LIMIT */ c.c3, p.c0 * 0 z from p left outer join c on 1 = 0 order by c.c3 desc limit 2;

evaluate 'Case 5: an ON clause that reads both tables, and an inner join by the foreign key; result = 2 2 and 1 1, then 20 2';
select c.c3, p.c0 from p left outer join c on c.c3 = p.c0 order by c.c3 desc limit 2;
select c.c0, p.c0 from c inner join p on c.c3 = p.c0 order by c.c0 desc limit 1;

evaluate 'Case 6: the ordered table is on the kept side, with a sort limit under the join in both plans; result = 2 2 twice, then 2 2 2 twice';
--@queryplan
select /*+ RECOMPILE */ c.c3, p.c0 * 0 z from c left outer join p on c.c2 like c.c2 order by c.c3 desc limit 2;
select /*+ NO_SORT_LIMIT */ c.c3, p.c0 * 0 z from c left outer join p on c.c2 like c.c2 order by c.c3 desc limit 2;
--@queryplan
select /*+ RECOMPILE */ c.c3, p.c0 * 0 z from p right outer join c on c.c2 like c.c2 order by c.c3 desc limit 3;
select /*+ NO_SORT_LIMIT */ c.c3, p.c0 * 0 z from p right outer join c on c.c2 like c.c2 order by c.c3 desc limit 3;

drop table c, p;
