/**
 *  This test case verifies CBRD-26872: Add explicit SEMI JOIN / ANTI JOIN syntax for subquery unnesting
 *
 *  ta SEMI JOIN tb ON ... returns a ta row once when at least one tb row satisfies the ON condition,
 *  and ta ANTI JOIN tb ON ... returns the ta rows for which no tb row does. SEMI and ANTI became
 *  reserved words. A column of the inner table can be read only in the ON condition of its own join,
 *  that ON condition must hold a condition that joins the inner table with a table on its left, and
 *  neither join can be used in the FROM of a hierarchical query.
 *
 *  Cases 1 and 2 print the plan of the join, which runs as a nested loop join of its join type.
 *  CTP masks the numbers of a plan.
 *  A statement that breaks a rule fails with -494, the code of every semantic error. The refused
 *  statements of Cases 4 to 8 are the join of Case 1 and the join of Case 2 with an inner column
 *  in one more place. Cases 9 and 10 also run the form that is accepted.
 *
 *  ta (ca, cb) = (1, 10), (2, 20), (3, 30), (NULL, 40)
 *  tb (ca, cb) = (1, 100), (1, 101), (3, 300), (NULL, 400)
 *  tc (ca)     = no rows, named only by the refused join of Case 8
 *
 *  Coverage:
 *    Case 1:   SEMI JOIN returns a left row once for two matching inner rows, a NULL key matches
 *              no row, and * holds the left columns only
 *    Case 2:   ANTI JOIN returns the left rows with no matching inner row, the row with a NULL key
 *              included, and * holds the left columns only
 *    Case 3:   SEMI and ANTI are refused as identifiers unless they are quoted
 *    Case 4:   an inner column in the select list is refused, for SEMI and ANTI JOIN
 *    Case 5:   an inner column in WHERE is refused, for SEMI and ANTI JOIN
 *    Case 6:   an inner column in GROUP BY or in HAVING is refused, for SEMI and ANTI JOIN
 *    Case 7:   an inner column in ORDER BY is refused, for SEMI and ANTI JOIN
 *    Case 8:   an inner column in the ON of a later join is refused, for SEMI and ANTI JOIN
 *    Case 9:   no ON, an ON on the inner table alone, and an ON with separate conditions on the
 *              two tables are refused, an ON that also joins the two tables runs and its other
 *              condition takes part in the match, for SEMI and ANTI JOIN
 *    Case 10:  a SEMI or ANTI JOIN in the FROM of a hierarchical query is refused, inside a
 *              subquery of that FROM it runs
 */

drop table if exists ta, tb, tc, [semi];

create table ta (ca int, cb int);
create table tb (ca int, cb int);
create table tc (ca int);

insert into ta values (1, 10), (2, 20), (3, 30), (null, 40);
insert into tb values (1, 100), (1, 101), (3, 300), (null, 400);


evaluate 'Case 1: SEMI JOIN returns a left row once for two matching inner rows, a NULL key matches no row, and * holds the left columns only';
--@queryplan
select /*+ use_nl */ * from ta semi join tb on tb.ca = ta.ca order by 1, 2;


evaluate 'Case 2: ANTI JOIN returns the left rows with no matching inner row, the row with a NULL key included, and * holds the left columns only';
--@queryplan
select /*+ use_nl */ * from ta anti join tb on tb.ca = ta.ca order by 1, 2;


evaluate 'Case 3: SEMI and ANTI are refused as identifiers unless they are quoted';
create table semi (ca int);
create table [semi] (anti int);
select count(*) as cnt from db_class where class_name = 'semi';
create table [semi] ([anti] int);
select attr_name from db_attribute where class_name = 'semi';
drop table [semi];


evaluate 'Case 4: an inner column in the select list is refused, for SEMI and ANTI JOIN';
select ta.ca, tb.cb from ta semi join tb on tb.ca = ta.ca;
select ta.ca, tb.cb from ta anti join tb on tb.ca = ta.ca;


evaluate 'Case 5: an inner column in WHERE is refused, for SEMI and ANTI JOIN';
select ta.ca, ta.cb from ta semi join tb on tb.ca = ta.ca where tb.cb < 200;
select ta.ca, ta.cb from ta anti join tb on tb.ca = ta.ca where tb.cb < 200;


evaluate 'Case 6: an inner column in GROUP BY or in HAVING is refused, for SEMI and ANTI JOIN';
select count(*) as cnt from ta semi join tb on tb.ca = ta.ca group by tb.cb;
select count(*) as cnt from ta anti join tb on tb.ca = ta.ca group by tb.cb;
select ta.cb, count(*) as cnt from ta semi join tb on tb.ca = ta.ca group by ta.cb having max(tb.ca) > 1;
select ta.cb, count(*) as cnt from ta anti join tb on tb.ca = ta.ca group by ta.cb having max(tb.ca) > 1;


evaluate 'Case 7: an inner column in ORDER BY is refused, for SEMI and ANTI JOIN';
select ta.ca, ta.cb from ta semi join tb on tb.ca = ta.ca order by tb.cb;
select ta.ca, ta.cb from ta anti join tb on tb.ca = ta.ca order by tb.cb;


evaluate 'Case 8: an inner column in the ON of a later join is refused, for SEMI and ANTI JOIN';
select ta.ca, ta.cb from ta semi join tb on tb.ca = ta.ca inner join tc on tc.ca = tb.ca;
select ta.ca, ta.cb from ta anti join tb on tb.ca = ta.ca inner join tc on tc.ca = tb.ca;


evaluate 'Case 9: no ON, an ON on the inner table alone, and an ON with separate conditions on the two tables are refused; an ON that also joins the two tables runs and its other condition takes part in the match, for SEMI and ANTI JOIN';
select ta.ca, ta.cb from ta semi join tb;
select ta.ca, ta.cb from ta anti join tb;
select ta.ca, ta.cb from ta semi join tb on tb.cb > 200;
select ta.ca, ta.cb from ta anti join tb on tb.cb > 200;
select ta.ca, ta.cb from ta semi join tb on ta.cb > 10 and tb.cb > 200;
select ta.ca, ta.cb from ta anti join tb on ta.cb > 10 and tb.cb > 200;
select ta.ca, ta.cb from ta semi join tb on tb.ca = ta.ca and tb.cb > 200;
select ta.ca, ta.cb from ta anti join tb on tb.ca = ta.ca and tb.cb > 200 order by 1, 2;


evaluate 'Case 10: a SEMI or ANTI JOIN in the FROM of a hierarchical query is refused; inside a subquery of that FROM it runs';
select ta.ca, level as lv from ta semi join tb on tb.ca = ta.ca start with ta.ca = 1 connect by prior ta.ca = ta.ca - 2;
select d.ca, level as lv from (select ta.ca from ta semi join tb on tb.ca = ta.ca) d start with d.ca = 1 connect by prior d.ca = d.ca - 2 order by 1, 2;
select ta.ca, level as lv from ta anti join tb on tb.ca = ta.ca start with ta.ca = 2 connect by prior ta.ca = ta.ca - 2;
select d.ca, level as lv from (select ta.ca from ta anti join tb on tb.ca = ta.ca) d start with d.ca = 2 connect by prior d.ca = d.ca - 2;


drop table ta, tb, tc;
