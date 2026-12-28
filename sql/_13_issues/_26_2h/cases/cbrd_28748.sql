/**
 *  This test case verifies CBRD-28748: a host variable under a date or time function read in rows where its value was never published
 *
 *  A WHERE whose disjunction holds a conjunction of more than 16 terms is distributed into one OR term per
 *  conjunct, and each term carries a copy of the other disjunct.  The expression compiler published the
 *  host variable inside the cast of a date or time function only in the range of the first copy, and the
 *  other copies read that cell.  In rows where the first copy was skipped (its own disjunct was true) the
 *  other copies read a cell nobody had published, and the query lost the row.  After the fix each copy
 *  publishes its own value.
 *
 *  Coverage:
 *    Case 1:  YEAR of a bound DATE - the rows where only the later copies run come back
 *    Case 2:  the same query with a literal - the same rows
 *    Case 3:  the prepared query run again - the same rows
 *    Case 4:  HOUR of a bound TIME - the rows where only the later copies run come back
 *    Case 5:  the same query with a literal - the same rows
 *    Case 6:  rows where the first copy runs as well - every row comes back
 */
drop table if exists t_late, t_mixed;
-- every row of t_late makes b = 2 true and a = 1 false: the first OR term skips its copy, the second runs its own
create table t_late (id int primary key, a int not null, b int not null, c int not null);
insert into t_late values (1, 5, 2, 1), (2, 5, 2, 2), (3, 5, 2, 3);
-- t_mixed also has rows where b = 2 is false, so the first copy runs there
create table t_mixed (id int primary key, a int not null, b int not null, c int not null);
insert into t_mixed values (1, 5, 2, 1), (2, 1, 0, 2), (3, 5, 2, 3), (4, 1, 0, 4);

evaluate 'Case 1: YEAR of a bound DATE returns the rows where only the later copies run; result = ids 1, 2, 3';
prepare q_date from 'select id, c from t_late where (a = 1 and b = 2 and b <> -1 and b <> -2 and b <> -3 and b <> -4 and b <> -5 and b <> -6 and b <> -7 and b <> -8 and b <> -9 and b <> -10 and b <> -11 and b <> -12 and b <> -13 and b <> -14 and b <> -15) or year (cast (? as date)) + c > 2000 order by id';
execute q_date using '2026-01-01';

evaluate 'Case 2: the same query with a literal returns the same rows';
select id, c from t_late where (a = 1 and b = 2 and b <> -1 and b <> -2 and b <> -3 and b <> -4 and b <> -5 and b <> -6 and b <> -7 and b <> -8 and b <> -9 and b <> -10 and b <> -11 and b <> -12 and b <> -13 and b <> -14 and b <> -15) or year (cast ('2026-01-01' as date)) + c > 2000 order by id;

evaluate 'Case 3: the prepared query run again returns the same rows';
execute q_date using '2026-01-01';
deallocate prepare q_date;

evaluate 'Case 4: HOUR of a bound TIME returns the rows where only the later copies run; result = ids 1, 2, 3';
prepare q_time from 'select id, c from t_late where (a = 1 and b = 2 and b <> -1 and b <> -2 and b <> -3 and b <> -4 and b <> -5 and b <> -6 and b <> -7 and b <> -8 and b <> -9 and b <> -10 and b <> -11 and b <> -12 and b <> -13 and b <> -14 and b <> -15) or hour (cast (? as time)) + c > 10 order by id';
execute q_time using '12:00:00';
deallocate prepare q_time;

evaluate 'Case 5: the same query with a literal returns the same rows';
select id, c from t_late where (a = 1 and b = 2 and b <> -1 and b <> -2 and b <> -3 and b <> -4 and b <> -5 and b <> -6 and b <> -7 and b <> -8 and b <> -9 and b <> -10 and b <> -11 and b <> -12 and b <> -13 and b <> -14 and b <> -15) or hour (cast ('12:00:00' as time)) + c > 10 order by id;

evaluate 'Case 6: rows where the first copy runs as well all come back; result = ids 1 to 4';
prepare q_mixed from 'select id, c from t_mixed where (a = 1 and b = 2 and b <> -1 and b <> -2 and b <> -3 and b <> -4 and b <> -5 and b <> -6 and b <> -7 and b <> -8 and b <> -9 and b <> -10 and b <> -11 and b <> -12 and b <> -13 and b <> -14 and b <> -15) or year (cast (? as date)) + c > 2000 order by id';
execute q_mixed using '2026-01-01';
deallocate prepare q_mixed;

drop table t_late, t_mixed;
