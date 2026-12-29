/**
 *  This test case verifies CBRD-27176: Remove GROUP BY columns functionally dependent on a primary/unique key
 *
 *  When the GROUP BY clause holds every column of the primary key of a table, or of a unique key of
 *  it whose columns are all NOT NULL, the other GROUP BY columns of that table cannot split a group,
 *  and the grouping key drops them. The rows of the result stay the same.
 *
 *  The cases where a column must leave the grouping key print the plan: the GROUP BY clause of the
 *  statement under Query stmt holds the columns that are left. CTP masks the numbers of a plan.
 *  Each of these queries is followed by the same query on a copy of the table that has no key, where
 *  no column leaves, so the two results must match row by row.
 *  The cases where no column may leave use rows that fall into one group when a column is dropped,
 *  so the result shows it.
 *
 *  ta (ca, cb, cc), ca is the primary key              (1, 20, 100), (2, 10, 200), (3, 20, 300)
 *  tb (ca, cb), no key                                 (1, 7), (1, 7), (1, 8), (2, 7)
 *  tc (ca, cb, cc), (ca, cb) is the primary key        (1, 1, 10), (1, 2, 20), (2, 1, 30)
 *  td (ca, cb, cc), ca is unique and NOT NULL,         (1, NULL, 10), (2, NULL, 20), (3, 5, 30)
 *                   cb is unique
 *  ta_plain, tc_plain, td_plain, no key                the rows of ta, tc and td
 *
 *  Coverage:
 *    Case 1:  the primary key in GROUP BY, the other column of the table leaves the grouping key
 *    Case 2:  a column written before the primary key leaves too, and the ORDER BY on it still
 *             orders the rows
 *    Case 3:  a join, the column of the table whose primary key is in GROUP BY leaves and the
 *             column of the other table stays
 *    Case 4:  a primary key of two columns, with both in GROUP BY the other column leaves, with
 *             one of them none does
 *    Case 5:  a unique key, NOT NULL lets the other column leave, a nullable one does not
 *    Case 6:  WITH ROLLUP keeps every column
 *    Case 7:  after the primary key is dropped, the statement run before groups on every column
 *             again
 *    Case 8:  after NOT NULL is removed from the unique column, the statement run before groups
 *             on every column again
 */

drop table if exists ta, tb, tc, td, ta_plain, tc_plain, td_plain;

create table ta (ca int primary key, cb int, cc int);
create table tb (ca int, cb int);
create table tc (ca int, cb int, cc int, primary key (ca, cb));
create table td (ca int not null unique, cb int unique, cc int);
create table ta_plain (ca int, cb int, cc int);
create table tc_plain (ca int, cb int, cc int);
create table td_plain (ca int, cb int, cc int);

insert into ta values (1, 20, 100), (2, 10, 200), (3, 20, 300);
insert into tb values (1, 7), (1, 7), (1, 8), (2, 7);
insert into tc values (1, 1, 10), (1, 2, 20), (2, 1, 30);
insert into td values (1, null, 10), (2, null, 20), (3, 5, 30);
insert into ta_plain select * from ta;
insert into tc_plain select * from tc;
insert into td_plain select * from td;


evaluate 'Case 1: the primary key in GROUP BY; the other column of the table leaves the grouping key';
--@queryplan
select ca, cb, sum(cc) as sum_cc from ta group by ca, cb order by ca;
select ca, cb, sum(cc) as sum_cc from ta_plain group by ca, cb order by ca;


evaluate 'Case 2: a column written before the primary key leaves too; the ORDER BY on it still orders the rows';
--@queryplan
select cb, ca, sum(cc) as sum_cc from ta group by cb, ca order by cb, ca;
select cb, ca, sum(cc) as sum_cc from ta_plain group by cb, ca order by cb, ca;


evaluate 'Case 3: a join; the column of the table whose primary key is in GROUP BY leaves and the column of the other table stays';
--@queryplan
select /*+ ordered use_nl */ ta.ca, ta.cb, tb.cb as tb_cb, count(*) as cnt from ta, tb where tb.ca = ta.ca group by ta.ca, ta.cb, tb.cb order by 1, 3;
select /*+ ordered use_nl */ ta.ca, ta.cb, tb.cb as tb_cb, count(*) as cnt from ta_plain ta, tb where tb.ca = ta.ca group by ta.ca, ta.cb, tb.cb order by 1, 3;


evaluate 'Case 4: a primary key of two columns; with both in GROUP BY the other column leaves, with one of them none does';
--@queryplan
select ca, cb, cc, count(*) as cnt from tc group by ca, cb, cc order by ca, cb;
select ca, cb, cc, count(*) as cnt from tc_plain group by ca, cb, cc order by ca, cb;
select ca, cc, count(*) as cnt from tc group by ca, cc order by ca, cc;


evaluate 'Case 5: a unique key; NOT NULL lets the other column leave, a nullable one does not';
--@queryplan
select ca, cc, count(*) as cnt from td group by ca, cc order by ca;
select ca, cc, count(*) as cnt from td_plain group by ca, cc order by ca;
select cb, cc, count(*) as cnt from td group by cb, cc order by cb, cc;


evaluate 'Case 6: WITH ROLLUP keeps every column; result = a subtotal row for each value of the primary key';
select x.ca, x.cb, x.cnt from (select ca, cb, count(*) as cnt from ta group by ca, cb with rollup) x order by 1, 2;


evaluate 'Case 7: after the primary key is dropped, the statement run before groups on every column again';
select ca, cb, count(*) as cnt from ta group by ca, cb order by ca, cb;
alter table ta drop primary key;
insert into ta values (1, 30, 400);
select ca, cb, count(*) as cnt from ta group by ca, cb order by ca, cb;


evaluate 'Case 8: after NOT NULL is removed from the unique column, the statement run before groups on every column again';
select ca, cc, count(*) as cnt from td group by ca, cc order by ca, cc;
alter table td modify ca int null;
insert into td values (null, 6, 40), (null, 7, 50);
select ca, cc, count(*) as cnt from td group by ca, cc order by ca, cc;


drop table ta, tb, tc, td, ta_plain, tc_plain, td_plain;
