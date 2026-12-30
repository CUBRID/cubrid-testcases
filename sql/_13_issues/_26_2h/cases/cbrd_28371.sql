/**
 *  This test case verifies CBRD-28371: A UNION ALL view member checks the range derived from a bound LIKE twice on
 *  every row before the LIKE
 *
 *  A LIKE on a pattern that is not a constant (a host variable or a session variable) gets a range derived from it,
 *  col >= like_match_lower_bound (p) AND col < like_match_upper_bound (p). mq_copypush_sargable_terms () pushes the
 *  LIKE and that range into each member of the view as two terms, and qo_rewrite_like_terms () of the member derived
 *  the range from the LIKE a second time. The WHERE of an UPDATE or a DELETE goes through the same rewrite twice, so
 *  its LIKE met its own range again as well. With the fix qo_rewrite_like_terms () derives no range from a LIKE that
 *  has had its range derived when a range derived from a LIKE on the same column is already among the terms.
 *
 *  The plan of each query lists the WHERE of each member, so it shows how many ranges the member carries.
 *  Cases 1 to 4, 6 to 10, 12 and 13 fail without the fix. Cases 5 and 11 are controls, the same with and without the fix.
 *
 *  Coverage:
 *    Case 1:  LIKE on a session variable, members that read the column without a cast carry one range
 *    Case 2:  LIKE on a pattern concatenated from a session variable, one range in every member
 *    Case 3:  a prefix pattern with an index on two members, the range is the key range of both
 *    Case 4:  the first member casts the column, one range in every member
 *    Case 5:  the view returns the same rows as its tables read without the view
 *    Case 6:  PREPARE and EXECUTE USING with LIKE on a host variable, one range in every member
 *    Case 7:  PREPARE and EXECUTE USING with a pattern concatenated from a host variable, one range in every member
 *    Case 8:  two LIKEs with host variables on the same column, one range for each LIKE in every member
 *    Case 9:  branches of DIFFERENCE and INTERSECT views carry one range
 *    Case 10: UPDATE and DELETE of a table without a view carry one range and change only the matching rows
 *    Case 11: a table without a view carries one range, and a constant pattern that starts with % gets no range
 *    Case 12: a member with a constant LIKE of its own on the same column keeps it next to the pushed LIKE and range
 *    Case 13: LIKEs on two columns of a view whose first member casts one of them, one range for each LIKE in every
 *             member, also in the first member, where only the range on the other column is pushed with the LIKEs
 */
drop view if exists kc_v180;
drop view if exists kc_v;
drop view if exists kc_v_diff, kc_v_inter, kc_v_own;
drop table if exists kc_g, kc_g150, kc_e, kc_u;

create table kc_g (esntl_id char(20) primary key, mber_id varchar(60) not null, mber_nm varchar(180));
create table kc_g150 (esntl_id char(20) primary key, mber_id varchar(60) not null, mber_nm varchar(150));
create table kc_e (esntl_id char(20) primary key, entrprs_mber_id varchar(60) not null, cmpny_nm varchar(180));
create table kc_u (esntl_id char(20) primary key, emplyr_id varchar(60) not null, user_nm varchar(180));

insert into kc_g select 'G' || lpad(rownum, 19, '0'), 'id' || rownum, 'nm' || mod(rownum, 500) from db_class a, db_class b, db_class c limit 20000;
insert into kc_g150 select esntl_id, mber_id, mber_nm from kc_g;
insert into kc_e select 'E' || lpad(rownum, 19, '0'), 'eid' || rownum, 'nm' || mod(rownum, 500) from db_class a, db_class b, db_class c limit 20000;
insert into kc_u select 'U' || lpad(rownum, 19, '0'), 'uid' || rownum, 'nm' || mod(rownum, 500) from db_class a, db_class b limit 2000;

create view kc_v180 (esntl_id, user_id, user_nm, user_se) as
  select esntl_id, mber_id, mber_nm, 'GNR' from kc_g
  union all select esntl_id, entrprs_mber_id, cmpny_nm, 'ENT' from kc_e
  union all select esntl_id, emplyr_id, user_nm, 'USR' from kc_u;
create view kc_v (esntl_id, user_id, user_nm, user_se) as
  select esntl_id, mber_id, mber_nm, 'GNR' from kc_g150
  union all select esntl_id, entrprs_mber_id, cmpny_nm, 'ENT' from kc_e
  union all select esntl_id, emplyr_id, user_nm, 'USR' from kc_u;

update statistics on kc_g, kc_g150, kc_e, kc_u with fullscan;

set @p = '%nm17%';
set @w = 'nm17';
set @x = 'nm17%';
set @y = '%7';
set @z = '%id1%';

-- CTP masks the digits of a plan, so kc_v180 and kc_g150 print with a mark after kc_v and kc_g
evaluate 'Case 1: LIKE on a session variable, members that read the column without a cast carry one range';
--@queryplan
select count(*) from kc_v180 where user_nm like @p;

evaluate 'Case 2: LIKE on a pattern concatenated from a session variable, one range in every member';
--@queryplan
select count(*) from kc_v180 where user_nm like '%' || @w || '%';

evaluate 'Case 3: a prefix pattern with an index on two members, the range is the key range of both';
create index i_kc_g_nm on kc_g (mber_nm);
create index i_kc_e_nm on kc_e (cmpny_nm);
update statistics on kc_g, kc_e with fullscan;
--@queryplan
select count(*) from kc_v180 where user_nm like @x;
drop index i_kc_g_nm on kc_g;
drop index i_kc_e_nm on kc_e;

evaluate 'Case 4: the first member casts the column, one range in every member';
--@queryplan
select count(*) from kc_v where user_nm like @p;

evaluate 'Case 5: the view returns the same rows as its tables read without the view';
select (select count(*) from kc_g where mber_nm like '%nm17%')
     + (select count(*) from kc_e where cmpny_nm like '%nm17%')
     + (select count(*) from kc_u where user_nm like '%nm17%') as cnt_any,
       (select count(*) from kc_g where mber_nm like 'nm17%')
     + (select count(*) from kc_e where cmpny_nm like 'nm17%')
     + (select count(*) from kc_u where user_nm like 'nm17%') as cnt_prefix;

-- the rows of each member through the view, then the same rows read from the tables with a constant pattern
select user_se, count(*), min(esntl_id), max(esntl_id), min(user_id), max(user_id)
  from kc_v180 where user_nm like @p group by user_se order by user_se;
select 'ENT' as user_se, count(*), min(esntl_id), max(esntl_id), min(entrprs_mber_id), max(entrprs_mber_id)
  from kc_e where cmpny_nm like '%nm17%'
union all
select 'GNR', count(*), min(esntl_id), max(esntl_id), min(mber_id), max(mber_id)
  from kc_g where mber_nm like '%nm17%'
union all
select 'USR', count(*), min(esntl_id), max(esntl_id), min(emplyr_id), max(emplyr_id)
  from kc_u where user_nm like '%nm17%'
order by 1;

evaluate 'Case 6: PREPARE and EXECUTE USING with LIKE on a host variable, one range in every member';
--@queryplan
prepare q_like from 'select count(*) from kc_v180 where user_nm like ?';
--@queryplan
execute q_like using @p;
deallocate prepare q_like;

evaluate 'Case 7: PREPARE and EXECUTE USING with a pattern concatenated from a host variable, one range in every member';
--@queryplan
prepare q_concat from 'select count(*) from kc_v180 where user_nm like ''%'' || ? || ''%''';
--@queryplan
execute q_concat using @w;
deallocate prepare q_concat;

evaluate 'Case 8: two LIKEs with host variables on the same column, one range for each LIKE in every member';
--@queryplan
prepare q_two from 'select count(*) from kc_v180 where user_nm like ? and user_nm like ?';
--@queryplan
execute q_two using @x, @y;
deallocate prepare q_two;
-- the same rows read from the tables with constant patterns
select (select count(*) from kc_g where mber_nm like 'nm17%' and mber_nm like '%7')
     + (select count(*) from kc_e where cmpny_nm like 'nm17%' and cmpny_nm like '%7')
     + (select count(*) from kc_u where user_nm like 'nm17%' and user_nm like '%7') as cnt_two;

evaluate 'Case 9: branches of DIFFERENCE and INTERSECT views carry one range';
create view kc_v_diff (user_nm, user_id) as
  select mber_nm, mber_id from kc_g
  difference select user_nm, cast(substr(emplyr_id, 2) as varchar(60)) from kc_u;
create view kc_v_inter (user_nm) as
  select mber_nm from kc_g
  intersect select cmpny_nm from kc_e;
--@queryplan
select count(*) from kc_v_diff where user_nm like @p;
--@queryplan
select count(*) from kc_v_inter where user_nm like @p;

evaluate 'Case 10: UPDATE and DELETE of a table without a view carry one range and change only the matching rows';
--@queryplan
update kc_u set emplyr_id = 'renamed' where user_nm like @p;
select emplyr_id, count(*), min(user_nm), max(user_nm) from kc_u where emplyr_id = 'renamed' group by emplyr_id;
select count(*) from kc_u where user_nm like '%nm17%' and emplyr_id <> 'renamed';
--@queryplan
delete from kc_u where user_nm like @p;
select count(*) as cnt_left, count(case when user_nm like '%nm17%' then 1 end) as cnt_match from kc_u;

evaluate 'Case 11: a table without a view carries one range, and a constant pattern that starts with % gets no range';
--@queryplan
select count(*) from kc_g where mber_nm like @p;
-- this case reads kc_u after the DELETE of Case 10
--@queryplan
select count(*) from kc_v180 where user_nm like '%nm17%';

evaluate 'Case 12: a member with a constant LIKE of its own on the same column keeps it next to the pushed LIKE and range';
create view kc_v_own (user_nm, user_id) as
  select mber_nm, mber_id from kc_g where mber_nm like '%7'
  union all select cmpny_nm, entrprs_mber_id from kc_e;
--@queryplan
select count(*) from kc_v_own where user_nm like @p;
select (select count(*) from kc_g where mber_nm like '%7' and mber_nm like '%nm17%')
     + (select count(*) from kc_e where cmpny_nm like '%nm17%') as cnt_own;

evaluate 'Case 13: LIKEs on two columns of a view whose first member casts one of them, one range for each LIKE in every member';
-- this case reads kc_u after the DELETE of Case 10
--@queryplan
select count(*) from kc_v where user_nm like @p and user_id like @z;
-- the same rows read from the tables with constant patterns
select (select count(*) from kc_g150 where mber_nm like '%nm17%' and mber_id like '%id1%')
     + (select count(*) from kc_e where cmpny_nm like '%nm17%' and entrprs_mber_id like '%id1%')
     + (select count(*) from kc_u where user_nm like '%nm17%' and emplyr_id like '%id1%') as cnt_cols;

drop variable @p, @w, @x, @y, @z;
drop view kc_v_diff, kc_v_inter, kc_v_own;
drop view kc_v180;
drop view kc_v;
drop table kc_g, kc_g150, kc_e, kc_u;
