/**
 *  This test case verifies CBRD-28282: An index range scan returns the key after an inclusive upper bound that equals the lower fence key of a leaf
 *
 *  A scan compared the bound at its end with the whole lower fence key of a compressed leaf first, and
 *  when the two were equal it took every key of that leaf as equal to the bound. The fix compares the
 *  rest of the key also in that case. Cases 1 and 2 try every key of a = 1 as the end of a range, so
 *  they meet each leaf fence key whatever key a leaf split leaves there. Cases 3 and 4 use b = 4468, the
 *  lower fence key of a leaf under CTP when the fix was written. The subqueries of Cases 1 and 2 force
 *  the index so that the check does not depend on the plan.
 *
 *  Coverage:
 *    Case 1:  an ascending scan ending at each key with that key filtered out returns 4 keys, for every key
 *    Case 2:  a descending scan ending at each key returns 5 keys, for every key
 *    Case 3:  an ascending scan whose inclusive upper key is filtered out stops before the next key
 *    Case 4:  descending scans ending at 4468 return every key in the range
 */
drop table if exists t;

-- 6,000 keys per value of a: the inserts split the leaves of i_t_ab, and each leaf after a split is compressed with a common prefix of column a
create table t (a int, b int);
create index i_t_ab on t (a, b);
insert into t select mod(rownum, 3), rownum from db_class a, db_class b, db_class c limit 18000;

evaluate 'Case 1: an ascending scan ending at each key with that key filtered out returns 4 keys, for every key';
select count(*) as wrong_ends from t o
where o.a = 1 and o.b > 12
  and (select count(*) from t i where i.a = 1 and i.b between o.b - 12 and o.b and i.b <> o.b using index i_t_ab(+)) <> 4;

evaluate 'Case 2: a descending scan ending at each key returns 5 keys, for every key';
select count(*) as wrong_ends from t o
where o.a = 1 and o.b < 17980
  and (select /*+ use_desc_idx */ count(*) from t i where i.a = 1 and i.b between o.b and o.b + 12 using index i_t_ab(+)) <> 5;

evaluate 'Case 3: an ascending scan whose inclusive upper key is filtered out stops before the next key';
select b from t where a = 1 and b between 4440 and 4468 and mod(b, 4) <> 0 order by b;

evaluate 'Case 4: descending scans ending at 4468 return every key in the range';
select /*+ use_desc_idx */ b from t where a = 1 and b between 4468 and 4480 order by b desc;
select /*+ use_desc_idx */ b from t where a = 1 and b between 4468 and 4480 and mod(b, 4) <> 0 order by b desc;
select /*+ use_desc_idx */ b from t where a = 1 and b > 4468 and b <= 4480 order by b desc;

drop table if exists t;
