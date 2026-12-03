/**
 *  This test case verifies CBRD-28551: MIN/MAX at the bound of a multi-column index whose first column
 *  is NULL in every row leaks the prefixed key buffer of each key it skips
 *
 *  MIN or MAX of the first column of an index reads the leaf from the index bound and skips the keys
 *  whose first column is NULL. A key that shares a prefix with the other keys of its page comes back
 *  in a buffer of its own, and before the fix each skipped key leaked that buffer, so a debug server
 *  aborted at the end of the request. The fix clears the key of each skipped slot.
 *
 *  Coverage:
 *    Case 1:  MIN of a first column that is NULL in every row returns NULL
 *    Case 2:  MAX of the same column returns NULL
 *    Case 3:  the next statement runs on the same server
 *    Case 4:  MIN of the second column does not take the index bound and returns its smallest value
 *    Case 5:  MIN and MAX of a first column that holds strings long enough to be compressed in the key
 */

drop table if exists t_28551;

-- 20000 rows put the NULL keys on many leaf pages of 16K: the keys of one page share the prefix
-- (NULL, 'v<n>') that the leak needs, and the request-end check of a debug server catches it
create table t_28551 (a smallint, b varchar, c varchar);
create index i_t_28551 on t_28551 (a, b desc, c desc);
insert into t_28551 (b, c)
  select 'v' || to_char (mod (rownum, 20)), to_char (rownum) from db_class x, db_class y, db_class z limit 20000;

evaluate 'Case 1: MIN of a first column that is NULL in every row; result = NULL';
select min (a) from t_28551;

evaluate 'Case 2: MAX of the same column; result = NULL';
select max (a) from t_28551;

evaluate 'Case 3: the next statement runs on the same server; result = 20000';
select count (*) from t_28551;

evaluate 'Case 4: MIN of the second column; result = v0';
select min (b) from t_28551;

drop table t_28551;

-- strings of 300 bytes are stored compressed in the key, and reading the first column decompresses
-- them into a buffer of its own that the request must free
drop table if exists t_28551_c;
create table t_28551_c (a varchar, b int);
create index i_t_28551_c on t_28551_c (a, b);
insert into t_28551_c values (repeat ('x', 300), 1), (repeat ('y', 300), 2);

evaluate 'Case 5: MIN and MAX of a compressed first column; result = 300 x, 300 y';
select min (a) from t_28551_c;
select max (a) from t_28551_c;

drop table t_28551_c;
