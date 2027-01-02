/**
 *  CBRD-29584: a join with ORDER BY ... LIMIT keeps LIMIT rows before the join only when no dropped row is needed
 *
 *  A SORT-LIMIT plan ("temp(sort limit)" in a plan) sorts the tables of the ORDER BY and keeps the first LIMIT
 *  rows before it joins the other tables. The optimizer also chose it when the rows it drops were needed after the
 *  join, so the query returned fewer rows or a wrong value of an analytic function.
 *
 *  Each query is followed by a twin with NO_SORT_LIMIT, which must return the same rows.
 *
 *  Coverage:
 *  1    analytic functions that read rows after the current one: COUNT, NTILE, LEAD, LAG with a negative offset,
 *       COUNT inside an expression after a subquery
 *  2    ROW_NUMBER in another order than the ORDER BY
 *  3    a composite foreign key joined on one column, the other column is nullable
 *  4    ORDER BY a column of the inner side of a LEFT JOIN, joined to its primary key table
 *  5    case 4 with a RIGHT JOIN
 *  6    ROWNUM range in WHERE
 *  7    ROW_NUMBER, RANK, DENSE_RANK, LAG and FIRST_VALUE in the order of the ORDER BY keep the SORT-LIMIT plan
 *  8    a rank per partition keeps the SORT-LIMIT plan
 *  9    LEFT JOIN and a foreign key whose columns are all NOT NULL keep the SORT-LIMIT plan
 */

drop table if exists item, note, child, parent, line, unit;

create table item (id int primary key, grp int not null);
create table note (item_id int primary key, txt varchar (10));
insert into item select rownum, mod (rownum, 3) from db_class limit 30;
insert into note select id + 25, 'n' || id from item where id <= 5;

create table parent (pa int, pb int, primary key (pa, pb));
create table child (id int primary key, pa int not null, pb int, foreign key (pa, pb) references parent (pa, pb));
insert into parent select id, 1 from item;
insert into child values (1, 901, null), (2, 902, null);
insert into child select id + 2, id, 1 from item where id <= 20;

create table unit (id int primary key, name varchar (10));
create table line (id int primary key, unit_id int not null, foreign key (unit_id) references unit (id));
insert into unit select id, 'u' || id from item;
insert into line select id, 31 - id from item;

update statistics on item, note, parent, child, unit, line;


evaluate 'Case 1: analytic functions that read rows after the current one; expect the same values as with NO_SORT_LIMIT';
select /*+ recompile */ item.id, note.txt, count (*) over () cnt from item left join note on item.id = note.item_id order by item.id limit 3;
select /*+ recompile no_sort_limit */ item.id, note.txt, count (*) over () cnt from item left join note on item.id = note.item_id order by item.id limit 3;
select /*+ recompile */ item.id, note.txt, ntile (10) over (order by item.id) tile from item left join note on item.id = note.item_id order by item.id limit 4;
select /*+ recompile no_sort_limit */ item.id, note.txt, ntile (10) over (order by item.id) tile from item left join note on item.id = note.item_id order by item.id limit 4;
select /*+ recompile */ item.id, note.txt, lead (item.id) over (order by item.id) nxt from item left join note on item.id = note.item_id order by item.id limit 3;
select /*+ recompile no_sort_limit */ item.id, note.txt, lead (item.id) over (order by item.id) nxt from item left join note on item.id = note.item_id order by item.id limit 3;
select /*+ recompile */ item.id, note.txt, lag (item.id, -2) over (order by item.id) nxt from item left join note on item.id = note.item_id order by item.id limit 3;
select /*+ recompile no_sort_limit */ item.id, note.txt, lag (item.id, -2) over (order by item.id) nxt from item left join note on item.id = note.item_id order by item.id limit 3;
select /*+ recompile */ item.id, note.txt, (select max (id) from unit) top, 1 + count (*) over () cnt from item left join note on item.id = note.item_id order by item.id limit 3;
select /*+ recompile no_sort_limit */ item.id, note.txt, (select max (id) from unit) top, 1 + count (*) over () cnt from item left join note on item.id = note.item_id order by item.id limit 3;


evaluate 'Case 2: ROW_NUMBER in another order than the ORDER BY; expect the same values as with NO_SORT_LIMIT';
select /*+ recompile */ item.id, note.txt, row_number () over (order by item.id) rn from item left join note on item.id = note.item_id order by item.id desc limit 3;
select /*+ recompile no_sort_limit */ item.id, note.txt, row_number () over (order by item.id) rn from item left join note on item.id = note.item_id order by item.id desc limit 3;


evaluate 'Case 3: a composite foreign key with a nullable column, joined on the other column; expect the same rows as with NO_SORT_LIMIT';
select /*+ recompile */ child.id, parent.pa from child, parent where child.pa = parent.pa order by child.id limit 2;
select /*+ recompile no_sort_limit */ child.id, parent.pa from child, parent where child.pa = parent.pa order by child.id limit 2;


-- the ON condition matches no line for most items: NULL sorts first
evaluate 'Case 4: ORDER BY the inner side of a LEFT JOIN; expect the same rows as with NO_SORT_LIMIT';
select /*+ recompile */ line.id, item.id, unit.name from item left join line on line.id = item.id + 27 inner join unit on line.unit_id = unit.id order by line.id limit 2;
select /*+ recompile no_sort_limit */ line.id, item.id, unit.name from item left join line on line.id = item.id + 27 inner join unit on line.unit_id = unit.id order by line.id limit 2;


evaluate 'Case 5: case 4 with a RIGHT JOIN; expect the same rows as with NO_SORT_LIMIT';
select /*+ recompile */ line.id, item.id, unit.name from line right join item on line.id = item.id + 27 inner join unit on line.unit_id = unit.id order by line.id limit 2;
select /*+ recompile no_sort_limit */ line.id, item.id, unit.name from line right join item on line.id = item.id + 27 inner join unit on line.unit_id = unit.id order by line.id limit 2;


evaluate 'Case 6: ROWNUM range in WHERE; expect as many rows as with NO_SORT_LIMIT';
select /*+ recompile */ 'row' r, unit.name is not null has_unit from line, unit where line.unit_id = unit.id and rownum between 5 and 20 order by line.id for orderby_num () <= 3;
select /*+ recompile no_sort_limit */ 'row' r, unit.name is not null has_unit from line, unit where line.unit_id = unit.id and rownum between 5 and 20 order by line.id for orderby_num () <= 3;


evaluate 'Case 7: functions that read only the rows before, in the order of the ORDER BY; expect temp(sort limit) in the plans and the same rows as with NO_SORT_LIMIT';
--@queryplan
select /*+ recompile */ item.id, note.txt, row_number () over (order by item.id) rn from item left join note on item.id = note.item_id order by item.id limit 3;
select /*+ recompile no_sort_limit */ item.id, note.txt, row_number () over (order by item.id) rn from item left join note on item.id = note.item_id order by item.id limit 3;
--@queryplan
select /*+ recompile */ item.grp, item.id, note.txt, rank () over (order by item.grp) rnk, dense_rank () over (order by item.grp) drnk from item left join note on item.id = note.item_id order by item.grp, item.id limit 12;
select /*+ recompile no_sort_limit */ item.grp, item.id, note.txt, rank () over (order by item.grp) rnk, dense_rank () over (order by item.grp) drnk from item left join note on item.id = note.item_id order by item.grp, item.id limit 12;
--@queryplan
select /*+ recompile */ item.id, note.txt, lag (item.id) over (order by item.id) prv, first_value (item.id) over (order by item.id) fst from item left join note on item.id = note.item_id order by item.id limit 3;
select /*+ recompile no_sort_limit */ item.id, note.txt, lag (item.id) over (order by item.id) prv, first_value (item.id) over (order by item.id) fst from item left join note on item.id = note.item_id order by item.id limit 3;


evaluate 'Case 8: a rank per partition; expect temp(sort limit) in the plan and the same rows as with NO_SORT_LIMIT';
--@queryplan
select /*+ recompile */ item.grp, item.id, note.txt, row_number () over (partition by item.grp order by item.id) rn from item left join note on item.id = note.item_id order by item.grp, item.id limit 12;
select /*+ recompile no_sort_limit */ item.grp, item.id, note.txt, row_number () over (partition by item.grp order by item.id) rn from item left join note on item.id = note.item_id order by item.grp, item.id limit 12;


evaluate 'Case 9: LEFT JOIN and a NOT NULL foreign key; expect temp(sort limit) in the plans and the same rows as with NO_SORT_LIMIT';
--@queryplan
select /*+ recompile */ item.id, note.txt from item left join note on item.id = note.item_id order by item.id limit 3;
select /*+ recompile no_sort_limit */ item.id, note.txt from item left join note on item.id = note.item_id order by item.id limit 3;
--@queryplan
select /*+ recompile */ line.id, unit.name from line, unit where line.unit_id = unit.id order by line.id limit 3;
select /*+ recompile no_sort_limit */ line.id, unit.name from line, unit where line.unit_id = unit.id order by line.id limit 3;


drop table child, parent, line, unit, note, item;
