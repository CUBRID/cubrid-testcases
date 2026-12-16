/**
 *  This test case verifies CBRD-28786: LIMIT fails with an addition overflow on INTEGER binds whose sum exceeds 2147483647
 *
 *  The LIMIT rewrite compares the row number with offset + count. Before the fix the sum of two INTEGER binds
 *  was added as INTEGER, so 5 and 2147483647 failed with an overflow error on every path.
 *  Now the sum of two SMALLINT or INTEGER operands is added as BIGINT, and each case gives the rows of the same
 *  LIMIT written with literals.
 *
 *  Each case runs the LIMIT with literals first and then with binds. Case 2 prints the plan of the
 *  execution with binds, an index scan that skips the sort and stops at offset + count (CBRD-28803).
 *  Cases 3, 5 and 6 add a string literal of 300 characters, so the statement is compiled again with the bound
 *  values at each execution instead of being prepared.
 *
 *  Coverage:
 *    Case 1:  ORDER BY a column without an index, LIMIT 5, 2147483647 reads rows 6 to 10
 *    Case 2:  ORDER BY the primary key read in index order, LIMIT 5, 2147483647 reads rows 6 to 10
 *    Case 3:  a statement compiled again with the bound values, LIMIT 5, 2147483647 reads rows 6 to 10
 *    Case 4:  LIMIT 3, 4 that does not overflow reads rows 4 to 7 as before
 *    Case 5:  SMALLINT binds 5 and 32767 whose sum exceeds 32767 read rows 6 to 10, prepared and compiled again
 *    Case 6:  a literal offset 5 and an INTEGER bound count 2147483647 read rows 6 to 10, prepared and compiled again
 *    Case 7:  GROUP BY with INTEGER binds, LIMIT 5, 2147483647 on the groups reads groups 6 to 10
 */

drop table if exists t;
create table t (id int primary key, v int, c varchar(10));
insert into t select rownum, 11 - rownum, 'c' || rownum from db_class limit 10;

-- INTEGER binds: a literal in EXECUTE USING binds 2147483647 as BIGINT, which never overflowed
set @o = cast(5 as integer);
set @c = cast(2147483647 as integer);

evaluate 'Case 1: ORDER BY a column without an index, LIMIT 5, 2147483647; result = 6,7,8,9,10';
select nvl (group_concat (id order by id), '-') r from (select id from t order by v desc limit 5, 2147483647) x;
prepare s1 from 'select nvl (group_concat (id order by id), ''-'') r from (select id from t order by v desc limit ?, ?) x';
execute s1 using @o, @c;
deallocate prepare s1;

evaluate 'Case 2: ORDER BY the primary key in index order, LIMIT 5, 2147483647; result = 6,7,8,9,10';
select id from t where id > 0 order by id limit 5, 2147483647;
--@queryplan
prepare s2 from 'select id from t where id > 0 order by id limit ?, ?';
--@queryplan
execute s2 using @o, @c;
deallocate prepare s2;

evaluate 'Case 3: compiled again with the bound values, LIMIT 5, 2147483647; result = 6,7,8,9,10';
select nvl (group_concat (id order by id), '-') r from (select id from t where c <> 'xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx' order by v desc limit 5, 2147483647) x;
prepare s3 from 'select nvl (group_concat (id order by id), ''-'') r from (select id from t where c <> ''xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx'' order by v desc limit ?, ?) x';
execute s3 using @o, @c;
deallocate prepare s3;

evaluate 'Case 4: LIMIT 3, 4 that does not overflow; result = 4,5,6,7';
set @o = cast(3 as integer);
set @c = cast(4 as integer);
select nvl (group_concat (id order by id), '-') r from (select id from t order by v desc limit 3, 4) x;
prepare s4 from 'select nvl (group_concat (id order by id), ''-'') r from (select id from t order by v desc limit ?, ?) x';
execute s4 using @o, @c;
deallocate prepare s4;

evaluate 'Case 5: SMALLINT binds, LIMIT 5, 32767; result = 6,7,8,9,10';
set @so = cast(5 as smallint);
set @sc = cast(32767 as smallint);
select nvl (group_concat (id order by id), '-') r from (select id from t order by v desc limit 5, 32767) x;
prepare s5 from 'select nvl (group_concat (id order by id), ''-'') r from (select id from t order by v desc limit ?, ?) x';
execute s5 using @so, @sc;
deallocate prepare s5;
prepare r5 from 'select nvl (group_concat (id order by id), ''-'') r from (select id from t where c <> ''xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx'' order by v desc limit ?, ?) x';
execute r5 using @so, @sc;
deallocate prepare r5;

evaluate 'Case 6: a literal offset and an INTEGER bound count, LIMIT 5, 2147483647; result = 6,7,8,9,10';
set @c = cast(2147483647 as integer);
prepare s6 from 'select nvl (group_concat (id order by id), ''-'') r from (select id from t order by v desc limit 5, ?) x';
execute s6 using @c;
deallocate prepare s6;
prepare r6 from 'select nvl (group_concat (id order by id), ''-'') r from (select id from t where c <> ''xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx'' order by v desc limit 5, ?) x';
execute r6 using @c;
deallocate prepare r6;

evaluate 'Case 7: GROUP BY with INTEGER binds, LIMIT 5, 2147483647 on the groups; result = 6,7,8,9,10';
set @o = cast(5 as integer);
select nvl (group_concat (id order by id), '-') r from (select id from t group by id limit 5, 2147483647) x;
prepare s7 from 'select nvl (group_concat (id order by id), ''-'') r from (select id from t group by id limit ?, ?) x';
execute s7 using @o, @c;
deallocate prepare s7;

drop variable @o, @c, @so, @sc;
drop table t;
