/**
 *  This test case verifies CBRD-29528: an assignment to a session variable in HAVING ran once a row
 *
 *  A HAVING term without an aggregate is moved to WHERE. A term that assigns to a session variable was moved
 *  too, so the assignment ran for each row and groups were lost. Now a term that assigns to a session
 *  variable stays in HAVING, and so does a term that reads a variable that HAVING or the select list
 *  assigns. The cases print the groups and the value of the variable after the query, and the plans show
 *  which terms are still moved.
 *
 *  Coverage:
 *    Case 1:  an assignment in HAVING runs once a group
 *    Case 2:  an assignment beside a term that is moved runs once a group
 *    Case 3:  a term that reads the variable beside the assignment reads the value of the group before
 *    Case 4:  an assignment under OR that is never reached does not run
 *    Case 5:  an assignment in HAVING of WITH ROLLUP runs for each group and for the total
 *    Case 6:  a term without a session variable is still moved to WHERE
 *    Case 7:  a term that reads a variable is still moved to WHERE when the query assigns none
 *    Case 8:  the same when the select list assigns another variable
 *    Case 9:  the same when a derived table assigns another variable
 *    Case 10: the same in a subquery followed by an assignment in the outer select list
 *    Case 11: the same when HAVING itself assigns another variable
 *    Case 12: a term that reads a variable that WHERE assigns gives the same groups with an index and without
 *    Case 13: the same for a variable that the select list assigns
 *    Case 14: the same for a variable that ORDER BY assigns
 */

drop table if exists t_hav;

create table t_hav (c_grp int, c_val int);
create index i_hav_grp on t_hav (c_grp);
insert into t_hav values (1, 10), (1, 11), (2, 20), (2, 21), (3, 30), (3, 31);

evaluate 'Case 1: an assignment in HAVING runs once a group';
set @v_cnt = 0;
select c_grp from t_hav group by c_grp having (@v_cnt := @v_cnt + 1) <= 2 order by c_grp;
select @v_cnt;

evaluate 'Case 2: an assignment beside a term that is moved runs once a group';
set @v_cnt = 0;
--@queryplan
select /*+ recompile */ c_grp from t_hav where c_grp > 0 group by c_grp having c_grp > 1 and (@v_cnt := @v_cnt + 1) <= 1 order by c_grp;
select @v_cnt;

evaluate 'Case 3: a term that reads the variable beside the assignment reads the value of the group before';
set @v_cnt = 0;
--@queryplan
select /*+ recompile */ c_grp from t_hav where c_grp > 0 group by c_grp having @v_cnt < 2 and (@v_cnt := @v_cnt + 1) > 0 order by c_grp;
select @v_cnt;

evaluate 'Case 4: an assignment under OR that is never reached does not run';
set @v_cnt = 0;
select c_grp from t_hav group by c_grp having c_grp > 0 or (@v_cnt := @v_cnt + 1) <= 2 order by c_grp;
select @v_cnt;

evaluate 'Case 5: an assignment in HAVING of WITH ROLLUP runs for each group and for the total';
set @v_cnt = 0;
select count (*) from (select c_grp from t_hav group by c_grp with rollup having (@v_cnt := @v_cnt + 1) <= 2) t_roll;
select @v_cnt;

evaluate 'Case 6: a term without a session variable is still moved to WHERE';
--@queryplan
select /*+ recompile */ c_grp, count (*) from t_hav where c_grp > 0 group by c_grp having c_grp = 2;

evaluate 'Case 7: a term that reads a variable is still moved to WHERE when the query assigns none';
set @v_key = 2;
--@queryplan
select /*+ recompile */ c_grp, count (*) from t_hav where c_grp > 0 group by c_grp having c_grp = @v_key;

evaluate 'Case 8: a term that reads a variable is still moved to WHERE when the select list assigns another one';
set @v_cnt = 0;
--@queryplan
select /*+ recompile */ c_grp, count (*), @v_cnt := @v_cnt + 1 from t_hav where c_grp > 0 group by c_grp having c_grp = @v_key;

evaluate 'Case 9: a term that reads a variable is still moved to WHERE when a derived table assigns another one';
--@queryplan
select /*+ recompile ordered */ t_hav.c_grp, count (*) from (select @v_cnt := 0 as c_zero) t_init, t_hav where t_hav.c_grp > 0 group by t_hav.c_grp having t_hav.c_grp = @v_key;

evaluate 'Case 10: a term of a subquery is still moved to WHERE when the outer select list assigns after it';
set @v_cnt = 0;
--@queryplan
select /*+ recompile */ (select count (*) from t_hav where c_grp > 0 group by c_grp having c_grp = @v_key), @v_cnt := @v_cnt + 1 from db_root;

evaluate 'Case 11: a term that reads a variable is still moved to WHERE when HAVING assigns another one';
set @v_cnt = 0;
--@queryplan
select /*+ recompile */ c_grp, count (*) from t_hav where c_grp > 0 group by c_grp having c_grp = @v_key and (@v_cnt := @v_cnt + 1) > 0;
select @v_cnt;

evaluate 'Case 12: a term that reads a variable that WHERE assigns; groups 2 and 3 with an index and without';
set @v_cnt = 0;
select c_grp from t_hav where c_grp > 0 and (@v_cnt := @v_cnt + 1) > 0 group by c_grp having @v_cnt > 3 order by c_grp;
set @v_cnt = 0;
select c_grp from t_hav where c_grp > 0 and (@v_cnt := @v_cnt + 1) > 0 group by c_grp having @v_cnt > 3 using index none order by c_grp;

evaluate 'Case 13: a term that reads a variable that the select list assigns; groups 1 and 2 with an index and without';
set @v_cnt = 0;
select c_grp, @v_cnt := @v_cnt + 1 from t_hav where c_grp > 0 group by c_grp having @v_cnt < 2;
set @v_cnt = 0;
select c_grp, @v_cnt := @v_cnt + 1 from t_hav where c_grp > 0 group by c_grp having @v_cnt < 2 using index none;

evaluate 'Case 14: a term that reads a variable that ORDER BY assigns; groups 1 and 2 with an index and without';
set @v_cnt = 0;
select c_grp from t_hav where c_grp > 0 group by c_grp having @v_cnt < 2 order by (@v_cnt := @v_cnt + 1);
select @v_cnt;
set @v_cnt = 0;
select c_grp from t_hav where c_grp > 0 group by c_grp having @v_cnt < 2 using index none order by (@v_cnt := @v_cnt + 1);
select @v_cnt;

drop variable @v_cnt, @v_key;
drop table if exists t_hav;
