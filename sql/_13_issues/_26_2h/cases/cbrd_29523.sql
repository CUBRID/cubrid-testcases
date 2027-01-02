/**
 *  This test case verifies CBRD-29523: MIN and MAX over a prefix length index return a value that is not the smallest or the largest
 *
 *  The key of a prefix length index holds only the first characters of a value, so the rows of one key are not in
 *  the order of the column. MIN and MAX were still read off the first row of the key at each end of the range.
 *  The fix reads every row of the range on such an index. Every query below names the index, because the data is
 *  small, and the first key and the last key of each range hold more than one value.
 *
 *  Coverage:
 *    Case 1:  MIN and MAX over a range of a prefix length index
 *    Case 2:  the same query without the index
 *    Case 3:  MIN and MAX in a correlated subquery
 *    Case 4:  MIN and MAX with HAVING
 *    Case 5:  a descending prefix length index
 *    Case 6:  a CHAR column with a NOT NULL constraint
 *    Case 7:  MAX through a prepared statement
 *    Case 8:  an index on the whole column still reads only the ends of the range (min_max_only in the trace)
 *    Case 9:  rows with NULL and with an empty string
 *    Case 10: a range without rows and a table without rows
 *    Case 11: a multibyte string
 */

drop table if exists t_pfx, t_desc, t_char, t_full, t_utf8;

create table t_pfx (s varchar(20));
insert into t_pfx values ('abcz'), ('abca'), ('abcm'), ('abd'), ('abdb'), ('abda');
create index i_pfx_s on t_pfx (s(3));

create table t_desc (s varchar(20));
insert into t_desc select s from t_pfx;
create index i_desc_s on t_desc (s(3) desc);

create table t_char (s char(8) not null);
insert into t_char select s from t_pfx;
create index i_char_s on t_char (s(3));

create table t_full (s varchar(20));
insert into t_full select s from t_pfx;
create index i_full_s on t_full (s);

evaluate 'Case 1: MIN and MAX over a range of a prefix length index; result = abca, abdb';
select min(s), max(s) from t_pfx use index (i_pfx_s) where s > 'a';
select min(s) from t_pfx use index (i_pfx_s) where s > 'a';
select max(s) from t_pfx use index (i_pfx_s) where s > 'a';

evaluate 'Case 2: the same query without the index; result = abca, abdb';
select min(s), max(s) from t_pfx where s > 'a' using index none;

evaluate 'Case 3: MIN and MAX in a correlated subquery; result = (a, abca, abdb), (abd, abda, abdb)';
select g.k, (select min(s) from t_pfx use index (i_pfx_s) where s > g.k) mn,
  (select max(s) from t_pfx use index (i_pfx_s) where s > g.k) mx
from (select 'a' k union all select 'abd') g order by 1;

evaluate 'Case 4: MIN and MAX with HAVING; result = 1 row, abdb';
select max(s) from t_pfx use index (i_pfx_s) where s > 'a' having min(s) < 'abcb';

evaluate 'Case 5: a descending prefix length index; result = abca, abdb';
select min(s), max(s) from t_desc use index (i_desc_s) where s > 'a';

evaluate 'Case 6: a CHAR column with a NOT NULL constraint; result = abca, abdb';
select min(s), max(s) from t_char use index (i_char_s) where s > 'a';

evaluate 'Case 7: MAX through a prepared statement; result = abdb and then abcz';
prepare q from 'select max(s) from t_pfx use index (i_pfx_s) where s < ?';
execute q using 'b';
execute q using 'abd';
deallocate prepare q;

evaluate 'Case 8: an index on the whole column still reads only the ends of the range';
set trace on;
select min(s), max(s) from t_full use index (i_full_s) where s > 'a';
show trace;
select min(s), max(s) from t_pfx use index (i_pfx_s) where s > 'a';
show trace;
set trace off;

evaluate 'Case 9: rows with NULL and with an empty string; result = (empty, abdb), (empty, abcz), (empty, abdb), (abca, abdb), (NULL, NULL)';
insert into t_pfx values (null), (null), ('');
insert into t_desc values (null), (null), ('');
select min(s), char_length(min(s)), max(s) from t_pfx use index (i_pfx_s) where s < 'b';
select min(s), char_length(min(s)), max(s) from t_pfx use index (i_pfx_s) where s < 'abd';
select min(s), char_length(min(s)), max(s) from t_desc use index (i_desc_s) where s < 'b';
select min(s), max(s) from t_pfx use index (i_pfx_s) where s >= 'abc' and s < 'abe';
select min(s), max(s) from t_pfx use index (i_pfx_s) where s is null;

evaluate 'Case 10: a range without rows and a table without rows; result = (NULL, NULL), (NULL, NULL)';
select min(s), max(s) from t_pfx use index (i_pfx_s) where s > 'b';
delete from t_pfx;
select min(s), max(s) from t_pfx use index (i_pfx_s) where s > 'a';

evaluate 'Case 11: a multibyte string; result = the 2nd and the 4th row inserted';
create table t_utf8 (s varchar(20) charset utf8);
insert into t_utf8 values (_utf8'가나다라'), (_utf8'가나다가'), (_utf8'가나라'), (_utf8'가나라마');
create index i_utf8_s on t_utf8 (s(3));
select min(s), max(s) from t_utf8 use index (i_utf8_s) where s > _utf8'가';

drop table t_pfx, t_desc, t_char, t_full, t_utf8;
