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
 *  Cases 1 to 4 fail without the fix. Case 5 is a control, the same with and without the fix.
 *
 *  Coverage:
 *    Case 1:  LIKE on a session variable, members that read the column without a cast carry one range
 *    Case 2:  LIKE on a pattern concatenated from a session variable, one range in every member
 *    Case 3:  a prefix pattern with an index on two members, the range is the key range of both
 *    Case 4:  the first member casts the column, one range in every member
 *    Case 5:  the view returns the same rows as its tables read without the view
 */
drop view if exists kc_v180;
drop view if exists kc_v;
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

drop variable @p, @w, @x;
drop view kc_v180;
drop view kc_v;
drop table kc_g, kc_g150, kc_e, kc_u;
