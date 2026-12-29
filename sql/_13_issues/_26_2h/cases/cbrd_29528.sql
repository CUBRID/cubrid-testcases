/**
 *  This test case verifies CBRD-29528: an assignment to a session variable in HAVING ran once a row
 *
 *  A HAVING term without an aggregate is moved to WHERE. A term that assigns to a session variable was moved
 *  too, so the assignment ran for each row and groups were lost. When the query assigns to a session
 *  variable, a term with a session variable now stays in HAVING. The cases print the groups and the value of
 *  the variable after the query, and the plans show which terms are still moved.
 *
 *  Coverage:
 *    Case 1:  an assignment in HAVING runs once a group
 *    Case 2:  an assignment beside a term that is moved runs once a group
 *    Case 3:  a term that reads the variable beside the assignment reads the value of the group before
 *    Case 4:  an assignment under OR that is never reached does not run
 *    Case 5:  an assignment in HAVING of WITH ROLLUP runs for each group and for the total
 *    Case 6:  a term without a session variable is still moved to WHERE
 *    Case 7:  a term that reads a variable is still moved to WHERE when the query assigns none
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

drop variable @v_cnt, @v_key;
drop table if exists t_hav;
