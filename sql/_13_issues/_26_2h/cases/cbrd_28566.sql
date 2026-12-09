/**
 *  This test case verifies CBRD-28566: two defects SQLancer found
 *
 *  1. An IN list that mixes a NULL with VARCHAR expressions of different lengths raised "Element value is not within
 *     the domain of the set." The element type of the list kept the length of its first VARCHAR element, and the cast
 *     that the NULL makes necessary failed on a longer element.
 *  2. In server mode, o.c LIKE i.c with i.c equal to the empty string missed the rows of the empty string. The upper
 *     bound of the LIKE range became a value that reached the server as the empty string.
 *  3. With that bound left to the server, a select list that computes the upper bound of an empty pattern writes the
 *     largest string into a list file. Its length was counted as 0 bytes while the empty string header was written,
 *     and a debug server stopped on the size check. A column holding the empty string did the same before the fix.
 *  4. A set element with no length (a LIKE bound of a column) took the length of the next VARCHAR element, and a value
 *     longer than the declared length of a collection column was stored without a check.
 *
 *  Coverage:
 *    Case 1: the issue - NOT IN with a NULL element and no match is unknown, the count 0
 *    Case 2: the longer element matches, not cut to the length of the first one
 *    Case 3: the elements in the other order, and with no NULL
 *    Case 4: a column on the left
 *    Case 5: a set of VARCHAR expressions of different lengths keeps every value whole, also in a table that
 *            CREATE TABLE AS SELECT makes from it, in either order of the elements
 *    Case 6: the issue - o.c LIKE i.c with i.c equal to the empty string in EXISTS, IN and an inner join
 *    Case 7: the same with i.c equal to a percent sign and to x and a percent sign, and o.c LIKE an empty literal
 *    Case 8: the LIKE bound functions in a select list, on an empty literal and on a column holding the empty string
 *    Case 9: a set with an element of no length is checked against the element length of a collection column
 */

drop table if exists t, o, i, ts_short_first, ts_long_first, tl, cl, cw;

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

evaluate 'Case 5: a set of VARCHAR expressions of different lengths keeps every value whole, also in a table that CREATE TABLE AS SELECT makes from it, in either order of the elements';
select {lower('Xu' || 'tw '), coalesce('1524' || '-196', 'x')} from t;
-- the element domain of the set becomes the element domain of the column, so a length cut to the first element fails to store the longer one
create table ts_short_first as select {lower('Xu' || 'tw '), coalesce('1524' || '-196', 'x')} s from t;
create table ts_long_first as select {coalesce('1524' || '-196', 'x'), lower('Xu' || 'tw ')} s from t;
show columns from ts_short_first;
show columns from ts_long_first;
select s from ts_short_first;
select s from ts_long_first;
drop table ts_short_first, ts_long_first;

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

evaluate 'Case 8: the LIKE bound functions in a select list, on an empty literal and on a column holding the empty string';
select /*+ RECOMPILE */ like_match_upper_bound('') from o where c = 'x';
select /*+ RECOMPILE */ like_match_lower_bound(''), like_match_upper_bound('abf') from o where c = 'x';
select c, like_match_upper_bound(c), like_match_lower_bound(c) from o order by 1;
select like_match_upper_bound(c) u, count(*) from o group by like_match_upper_bound(c) order by 1;

drop table o, i;

evaluate 'Case 9: a set with an element of no length is checked against the element length of a collection column';
create table tl (c varchar(20));
insert into tl values ('abc%');
create table cl (s sequence(varchar(1)));
create table cw (s sequence(varchar(20)));
insert into cl select {like_match_upper_bound(c), cast('a' as varchar(1))} from tl;
insert into cl select {cast('a' as varchar(1)), like_match_upper_bound(c)} from tl;
insert into cl select {cast('b' as varchar(1)), cast('a' as varchar(1))} from tl;
insert into cw select {like_match_upper_bound(c), cast('a' as varchar(1))} from tl;
insert into cw select {cast('a' as varchar(1)), like_match_upper_bound(c)} from tl;
select s from cl;
select s from cw order by 1;
drop table tl, cl, cw;
