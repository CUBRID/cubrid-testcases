/**
 *  This test case verifies CBRD-28566: two defects SQLancer found
 *
 *  1. An IN list that mixes a NULL with VARCHAR expressions of different lengths raised "Element value is not within
 *     the domain of the set." The element type of the list kept the length of its first VARCHAR element, and the cast
 *     that the NULL makes necessary failed on a longer element.
 *  2. In server mode, o.c LIKE i.c with i.c equal to the empty string missed the rows of the empty string. The upper
 *     bound of the LIKE range became a value that reached the server as the empty string.
 *
 *  Coverage:
 *    Case 1: the issue - NOT IN with a NULL element and no match is unknown, the count 0
 *    Case 2: the longer element matches, not cut to the length of the first one
 *    Case 3: the elements in the other order, and with no NULL
 *    Case 4: a column on the left
 *    Case 5: a set of VARCHAR expressions of different lengths keeps every value whole
 *    Case 6: the issue - o.c LIKE i.c with i.c equal to the empty string in EXISTS, IN and an inner join
 *    Case 7: the same with i.c equal to a percent sign and to x and a percent sign, and o.c LIKE an empty literal
 */

drop table if exists t, o, i;

create table t (c int, v varchar(20));
insert into t values (1, '1524-196');

evaluate 'Case 1: the issue - NOT IN with a NULL element and no match is unknown, the count 0';
select count(*) from t where cast(ceil(-7.2e8) as varchar) not in (lower('Xu' || 'tw '), coalesce('1524' || '-196', 'x'), substr('m+F/' || 's .6', 14, 14));
select count(*) from t where 'zz' not in (lower('Xu' || 'tw '), coalesce('1524' || '-196', 'x'), null);
select count(*) from t where 'zz' in (lower('Xu' || 'tw '), coalesce('1524' || '-196', 'x'), null);

evaluate 'Case 2: the longer element matches, not cut to the length of the first one';
select count(*) from t where '1524-196' in (lower('Xu' || 'tw '), coalesce('1524' || '-196', 'x'), null);
select count(*) from t where '1524-196' not in (lower('Xu' || 'tw '), coalesce('1524' || '-196', 'x'), null);
select count(*) from t where 'xutw ' in (lower('Xu' || 'tw '), coalesce('1524' || '-196', 'x'), null);

evaluate 'Case 3: the elements in the other order, and with no NULL';
select count(*) from t where '1524-196' in (coalesce('1524' || '-196', 'x'), lower('Xu' || 'tw '), null);
select count(*) from t where '1524-196' in (lower('Xu' || 'tw '), coalesce('1524' || '-196', 'x'));
select count(*) from t where 'zz' not in (lower('Xu' || 'tw '), coalesce('1524' || '-196', 'x'));

evaluate 'Case 4: a column on the left';
select count(*) from t where v in (lower('Xu' || 'tw '), coalesce('1524' || '-196', 'x'), null);
select count(*) from t where v not in (lower('Xu' || 'tw '), coalesce('1524' || '-196', 'x'), null);

evaluate 'Case 5: a set of VARCHAR expressions of different lengths keeps every value whole';
select {lower('Xu' || 'tw '), coalesce('1524' || '-196', 'x')} from t;

drop table t;

evaluate 'Case 6: the issue - o.c LIKE i.c with i.c equal to the empty string in EXISTS, IN and an inner join';
create table o (c varchar(20));
create table i (c varchar);
insert into o values (''), ('x'), ('xy');
insert into i values (''), ('%'), ('x%'), ('y');

select count(*) from o where exists (select 1 from i where o.c like i.c and i.c = '');
select count(*) from o where '' in (select i.c from i where o.c like i.c and i.c = '');
select count(*) from o, i where o.c like i.c and i.c = '';
select o.c from o where exists (select 1 from i where o.c like i.c and i.c = '') order by 1;

evaluate 'Case 7: the same with i.c equal to a percent sign and to x and a percent sign, and o.c LIKE an empty literal';
select count(*) from o where exists (select 1 from i where o.c like i.c and i.c = '%');
select count(*) from o where exists (select 1 from i where o.c like i.c and i.c = 'x%');
select count(*) from o where o.c like '';
select count(*) from o, i where o.c like i.c;

drop table o, i;
