--test: CBRD-28177 a ROWNUM alias range of a paging query which is wrapped in one more derived table (or view)
--test: Merging the wrapper moved only the first term of the ORDERBY_NUM () range of the paging query, so the other
--test: terms (the upper bound of 'rnum > ? and rnum <= ?') were lost and all the rows after the lower bound came back.
drop view if exists v28177;
drop table if exists t28177;
create table t28177 (a int, nm varchar(20));
insert into t28177 select rownum, 'n' || lpad (cast (rownum as varchar), 3, '0') from db_class c1, db_class c2 limit 100;
commit;

--test: Case 1. COUNT(*) over the wrapped page: 10
select count(*) as wrapped from (select * from (select rownum rnum, l.* from (select a, nm from t28177 order by nm desc) l) z where rnum > 0 and rnum <= 10) w;
--test: Case 2. the same page not wrapped: 10
select count(*) as unwrapped from (select rownum rnum, l.* from (select a, nm from t28177 order by nm desc) l) z where rnum > 0 and rnum <= 10;
--test: Case 3. the rows of the wrapped page: 10 rows
select rnum, a, nm from (select * from (select rownum rnum, l.* from (select a, nm from t28177 order by nm desc) l) z where rnum > 0 and rnum <= 10) w;
--test: Case 4. a later page: 3 rows
select rnum, a, nm from (select * from (select rownum rnum, l.* from (select a, nm from t28177 order by nm desc) l) z where rnum > 20 and rnum <= 23) w;
--test: Case 5. the upper bound written first (the lower bound was the one lost): 3 rows
select rnum, a, nm from (select * from (select rownum rnum, l.* from (select a, nm from t28177 order by nm desc) l) z where rnum <= 23 and rnum > 20) w;
--test: Case 6. three terms: 4 rows
select rnum, a, nm from (select * from (select rownum rnum, l.* from (select a, nm from t28177 order by nm desc) l) z where rnum >= 1 and rnum < 5 and rnum < 8) w;
--test: Case 7. wrapped twice: 3 rows, and 3
select rnum, a, nm from (select * from (select * from (select rownum rnum, l.* from (select a, nm from t28177 order by nm desc) l) z where rnum > 20 and rnum <= 23) w) w2;
select count(*) from (select * from (select * from (select rownum rnum, l.* from (select a, nm from t28177 order by nm desc) l) z where rnum > 20 and rnum <= 23) w) w2;
--test: Case 8. the bounds as host variables (the form of the application): 10, and 10 rows
prepare s1 from 'select count(*) from (select * from (select rownum rnum, l.* from (select a, nm from t28177 order by nm desc) l) z where rnum > ? and rnum <= ? + ?) w';
execute s1 using 0, 0, 10;
execute s1 using 90, 90, 10;
deallocate prepare s1;
prepare s2 from 'select rnum, a, nm from (select * from (select rownum rnum, l.* from (select a, nm from t28177 order by nm desc) l) z where rnum > ? and rnum <= ? + ?) w';
execute s2 using 10, 10, 10;
deallocate prepare s2;
--test: Case 9. the paging query as a view
create view v28177 as select * from (select rownum rnum, l.* from (select a, nm from t28177 order by nm desc) l) z where rnum > 20 and rnum <= 23;
select count(*) from v28177;
select rnum, a, nm from v28177;
select rnum, a, nm from (select * from v28177) w;
--test: Case 10. BETWEEN and NO_MERGE (correct before the fix as well): 10, 10
select count(*) from (select * from (select rownum rnum, l.* from (select a, nm from t28177 order by nm desc) l) z where rnum between 1 and 10) w;
select count(*) from (select /*+ NO_MERGE */ * from (select rownum rnum, l.* from (select a, nm from t28177 order by nm desc) l) z where rnum > 0 and rnum <= 10) w;

drop view v28177;
drop table t28177;
