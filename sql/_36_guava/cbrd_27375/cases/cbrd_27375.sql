/**
 *  This test case verifies CBRD-27375: Remove the GROUP BY operation when the GROUP BY clause holds
 *  every column of a primary or unique key and the query has an ORDER BY
 *
 *  When the GROUP BY clause holds every column of the primary key of each table in FROM, or of a
 *  unique key of it whose columns are all NOT NULL, each group is one row. When the query has no
 *  aggregate and has an ORDER BY that sets the order of its rows, the rewrite removes the clause.
 *
 *  The cases where the clause must go print the plan: the statement under Query stmt has no
 *  GROUP BY and keeps its ORDER BY. CTP masks the numbers of a plan.
 *  Each of these queries is followed by the same query on a copy of the table that has no key,
 *  where the clause stays, so the two results must match row by row.
 *  The cases where the clause must stay use rows that the query would return more than once, or
 *  in another order, without the clause, so the result shows it. Where the rows would be the same
 *  without the clause, the case prints the plan.
 *
 *  ta (ca, cb), ca is the primary key                  (2, 20), (3, 10), (1, 30)
 *  tb (ca, cb, cc), ca is unique and NOT NULL,         (20, NULL, 1), (30, 5, 2), (10, NULL, 1)
 *                   cb is unique
 *  tc (ca), no key                                     (1), (1), (2)
 *  td (ca, cp), ca is the primary key,                 (2, 1), (3, 1), (1, NULL)
 *               cp is the ca of the parent row
 *  ta_plain, tb_plain, no key                          the rows of ta and tb
 *
 *  Coverage:
 *    Case 1:  the primary key in GROUP BY with an ORDER BY that the GROUP BY covers, the clause
 *             goes and the ORDER BY stays
 *    Case 2:  a NOT NULL unique key in GROUP BY, the clause goes
 *    Case 3:  a join with the key of each table in GROUP BY, the clause goes
 *    Case 4:  a join with a table that has no key, the clause stays
 *    Case 5:  a nullable unique key in GROUP BY, the clause stays and the NULLs make one group
 *    Case 6:  no ORDER BY, the clause stays and the groups come in the order of GROUP BY
 *    Case 7:  HAVING, the clause stays
 *    Case 8:  WITH ROLLUP and an ORDER BY, the clause stays with its subtotal rows
 *    Case 9:  GROUPBY_NUM () in the select list, the clause stays
 *    Case 10: CONNECT BY, the clause stays and a row reached by two paths shows once
 *    Case 11: a LEFT OUTER JOIN with the key of each table in GROUP BY, the clause stays
 *    Case 12: an analytic function named in GROUP BY by its alias, the clause stays and the
 *             statement is refused
 *    Case 13: a derived table in FROM, the clause stays
 *    Case 14: ROWNUM in WHERE, the clause stays
 */

drop table if exists ta, tb, tc, td, ta_plain, tb_plain;

create table ta (ca int primary key, cb int);
create table tb (ca int not null unique, cb int unique, cc int);
create table tc (ca int);
create table td (ca int primary key, cp int);
create table ta_plain (ca int, cb int);
create table tb_plain (ca int, cb int, cc int);

insert into ta values (2, 20), (3, 10), (1, 30);
insert into tb values (20, null, 1), (30, 5, 2), (10, null, 1);
insert into tc values (1), (1), (2);
insert into td values (2, 1), (3, 1), (1, null);
insert into ta_plain select * from ta;
insert into tb_plain select * from tb;


evaluate 'Case 1: the primary key in GROUP BY with an ORDER BY that the GROUP BY covers; the clause goes and the ORDER BY stays';
--@queryplan
select ca, cb from ta group by ca, cb order by ca;
select ca, cb from ta_plain group by ca, cb order by ca;


evaluate 'Case 2: a NOT NULL unique key in GROUP BY; the clause goes';
--@queryplan
select ca, cc from tb group by ca, cc order by ca;
select ca, cc from tb_plain group by ca, cc order by ca;


evaluate 'Case 3: a join with the key of each table in GROUP BY; the clause goes';
--@queryplan
select /*+ ordered use_nl */ ta.ca, tb.ca as tb_ca from ta, tb where tb.cc = ta.ca group by ta.ca, tb.ca order by 1, 2;
select /*+ ordered use_nl */ ta.ca, tb.ca as tb_ca from ta_plain ta, tb where tb.cc = ta.ca group by ta.ca, tb.ca order by 1, 2;


evaluate 'Case 4: a join with a table that has no key; the clause stays and a row of ta that joins two rows of tc shows once';
select ta.ca, ta.cb from ta, tc where tc.ca = ta.ca group by ta.ca, ta.cb order by ta.ca;


evaluate 'Case 5: a nullable unique key in GROUP BY; the clause stays and the NULLs make one group';
select cb from tb group by cb order by cb;


evaluate 'Case 6: no ORDER BY; the clause stays and the groups come in the descending order of GROUP BY';
select ca from ta group by ca desc;


evaluate 'Case 7: HAVING; the clause stays';
select ca from ta group by ca having max(cb) > 15 order by ca;


evaluate 'Case 8: WITH ROLLUP and an ORDER BY; the clause stays with its subtotal rows';
select ca, cb from ta group by ca, cb with rollup order by ca, cb;


evaluate 'Case 9: GROUPBY_NUM () in the select list; the clause stays and numbers the groups';
select ca, groupby_num() as gn from ta group by ca order by ca;


evaluate 'Case 10: CONNECT BY; the clause stays and a row reached by two paths shows once';
select ca from td connect by prior ca = cp group by ca order by ca;


evaluate 'Case 11: a LEFT OUTER JOIN with the key of each table in GROUP BY; the clause stays';
--@queryplan
select /*+ ordered use_nl */ ta.ca, tb.ca as tb_ca from ta left outer join tb on tb.cc = ta.ca group by ta.ca, tb.ca order by 1, 2;


evaluate 'Case 12: an analytic function named in GROUP BY by its alias; the clause stays and the statement is refused';
select ca, row_number() over (order by ca) as rn from ta group by ca, rn order by ca;
select ca, row_number() over (order by ca) as rn from ta group by ca order by ca;


evaluate 'Case 13: a derived table in FROM; the clause stays and a row that the derived table holds twice shows once';
select x.ca from (select ca from ta union all select ca from ta) x group by x.ca order by x.ca;


evaluate 'Case 14: ROWNUM in WHERE; the clause stays';
-- rownum <= 10 keeps every row of ta, so only the plan shows whether the clause stayed
--@queryplan
select ca from ta where rownum <= 10 group by ca order by ca;


drop table ta, tb, tc, td, ta_plain, tb_plain;
