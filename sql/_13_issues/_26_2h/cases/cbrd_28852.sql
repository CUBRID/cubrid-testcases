/**
 *  This test case verifies CBRD-28852: a comparison of an ENUM column with NULL made the
 *  debug client abort in db_get_enum_short () while folding constants.
 *
 *  The type check wraps each value compared with an ENUM column in a conversion to the
 *  enumeration (PT_TO_ENUMERATION_VALUE). When that value is NULL, the conversion gives
 *  NULL, and constant folding read it as an enumeration value: the debug client (csql or
 *  the CAS) aborted, and the release client read a field that was never set. The fix folds
 *  the conversion of NULL to NULL, as the server does at run time.
 *
 *  A NULL literal next to another value in an IN list or a set takes this path whatever
 *  the plan cache does. A NULL bound to a host variable takes it only with the plan cache
 *  turned off (max_plan_cache_entries=0), which the shell case cbrd_28852 covers.
 *
 *  Coverage:
 *    Case 1:  e IN a list of red and NULL returns the row of red
 *    Case 2:  e NOT IN a list of red and NULL returns no row
 *    Case 3:  e = ANY of a set with red and NULL returns the row of red
 *    Case 4:  e IN a list of NULL and green returns the row of green
 *    Case 5:  the same IN list in DELETE and UPDATE changes the rows of red and blue
 *    Case 6:  a NULL cast to VARCHAR in the IN list returns the row of red, as before the fix
 *    Case 7:  PREPARE and EXECUTE USING NULL with the plan cache on return the same rows as before the fix
 */

drop table if exists t_enum;
create table t_enum (id int, e enum('red', 'green', 'blue'));
insert into t_enum values (1, 'red'), (2, 'green'), (3, null), (4, 'blue');

evaluate 'Case 1: IN list with a NULL literal; result = id 1';
select id, e from t_enum where e in ('red', null) order by id;

evaluate 'Case 2: NOT IN list with a NULL literal; result = no rows';
select id, e from t_enum where e not in ('red', null) order by id;

evaluate 'Case 3: = ANY of a set with a NULL literal; result = id 1';
select id, e from t_enum where e = any {'red', null} order by id;

evaluate 'Case 4: NULL literal first in the IN list; result = id 2';
select id, e from t_enum where e in (null, 'green') order by id;

evaluate 'Case 5: the IN list with a NULL literal in DELETE and UPDATE';
delete from t_enum where e in ('blue', null);
update t_enum set id = id + 10 where e in ('red', null);
select id, e from t_enum order by id;
drop table t_enum;
create table t_enum (id int, e enum('red', 'green', 'blue'));
insert into t_enum values (1, 'red'), (2, 'green'), (3, null), (4, 'blue');

evaluate 'Case 6: a NULL cast to VARCHAR in the IN list; result = id 1';
select id, e from t_enum where e in ('red', cast(null as varchar(5))) order by id;

evaluate 'Case 7: host variables bound to NULL with the plan cache on';
prepare q_eq from 'select id, e from t_enum where e = ? order by id';
execute q_eq using null;
deallocate prepare q_eq;
prepare q_nseq from 'select id, e from t_enum where e <=> ? order by id';
execute q_nseq using null;
deallocate prepare q_nseq;
prepare q_in from 'select id, e from t_enum where e in (?, ?) order by id';
execute q_in using null, 'red';
deallocate prepare q_in;

drop table t_enum;
