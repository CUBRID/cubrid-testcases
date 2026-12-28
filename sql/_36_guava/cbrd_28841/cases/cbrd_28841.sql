/**
 *  This test case verifies CBRD-28841: a condition that compares the primary key of the last table with values
 *  of two or more tables joined before it is the key range of an index join of that table.
 *
 *  Before the change a LEFT JOIN read the whole user table for each outer row, and an INNER JOIN made a cross
 *  join of the user table with the other tables and filtered it. The optimizer now joins the user table last
 *  and reads its primary key with the values of the earlier tables, as it did when the values came from one table.
 *
 *  Each case runs the query with a trace, whose INDEX SCAN line on mk_user shows the index join, and then the
 *  same query with USING INDEX NONE, which reads mk_user without an index as before the change. Both must
 *  print the same groups. The data has posts with no comment, owners and commenters that are NULL or match no
 *  user, and comments whose writer is the owner of the post, so the two keys of one outer row are equal.
 *
 *  Coverage:
 *    Case 1:  LEFT JOIN, OR of two equalities with values from two tables; result = USING INDEX NONE
 *    Case 2:  INNER JOIN, the same OR; result = USING INDEX NONE
 *    Case 3:  the same OR in a WHERE clause over a comma join; result = USING INDEX NONE
 *    Case 4:  INNER JOIN, IN of two values from two tables; result = USING INDEX NONE
 *    Case 5:  LEFT JOIN, an equality with a sum of two values from two tables; result = USING INDEX NONE
 *    Case 6:  INNER JOIN, BETWEEN with bounds from two tables; result = USING INDEX NONE
 *    Case 7:  INNER JOIN, OR of three equalities with values from three tables; result = USING INDEX NONE
 *    Case 8:  a condition no index can use stays a scan of mk_user; result = USING INDEX NONE
 *    Case 9:  the two earlier tables share no condition, mk_user stays a scan; result = USING INDEX NONE
 *    Case 10: the other tables already fill one partition to the size limit, mk_user stays a scan; result = USING INDEX NONE
 */

drop table if exists mk_user, mk_post, mk_comment, mk_tag;

-- the inner table: its primary key is the only index the cases can use, far more rows than one outer row reads
create table mk_user (id int primary key, nick varchar(10));
insert into mk_user select rownum, 'u' || rownum from db_class a, db_class b limit 300;
-- the first outer table: every fifth owner is NULL and every seventh matches no user
create table mk_post (id int primary key, owner int);
insert into mk_post select rownum, case when mod(rownum, 5) = 0 then null when mod(rownum, 7) = 0 then rownum + 1000 else mod(rownum * 37, 300) + 1 end from db_class limit 40;
-- the second outer table: posts above 30 get no comment, every sixth writer is NULL, every eleventh matches no user,
-- and every fourth writer is the owner of the post
create table mk_comment (id int primary key, post_id int, writer int);
insert into mk_comment select rownum, mod(rownum, 30) + 1, case when mod(rownum, 6) = 0 then null when mod(rownum, 11) = 0 then rownum + 2000 else mod(rownum * 53, 300) + 1 end from db_class a, db_class b limit 90;
update mk_comment c set writer = (select p.owner from mk_post p where p.id = c.post_id) where mod(c.id, 4) = 0 and mod(c.id, 6) <> 0 and mod(c.id, 11) <> 0;
-- the third outer table, for the OR of three tables
create table mk_tag (id int primary key, comment_id int, tagger int);
insert into mk_tag select rownum, mod(rownum, 60) + 1, mod(rownum * 29, 320) + 1 from db_class a, db_class b limit 120;
update statistics on mk_user, mk_post, mk_comment, mk_tag with fullscan;

set trace on;


evaluate 'Case 1: LEFT JOIN, OR of two equalities with values from two tables; result = USING INDEX NONE';
select /*+ recompile */ p.id, count(*), count(c.id), count(u.id), sum(u.id) from mk_post p left join mk_comment c on c.post_id = p.id left join mk_user u on u.id = p.owner or u.id = c.writer group by p.id order by p.id;
show trace;
select p.id, count(*), count(c.id), count(u.id), sum(u.id) from mk_post p left join mk_comment c on c.post_id = p.id left join mk_user u on u.id = p.owner or u.id = c.writer group by p.id using index none order by p.id;


evaluate 'Case 2: INNER JOIN, the same OR; result = USING INDEX NONE';
select /*+ recompile */ p.id, count(*), sum(u.id) from mk_post p join mk_comment c on c.post_id = p.id join mk_user u on u.id = p.owner or u.id = c.writer group by p.id order by p.id;
show trace;
select p.id, count(*), sum(u.id) from mk_post p join mk_comment c on c.post_id = p.id join mk_user u on u.id = p.owner or u.id = c.writer group by p.id using index none order by p.id;


evaluate 'Case 3: the same OR in a WHERE clause over a comma join; result = USING INDEX NONE';
select /*+ recompile */ p.id, count(*), sum(u.id) from mk_post p, mk_comment c, mk_user u where c.post_id = p.id and (u.id = p.owner or u.id = c.writer) group by p.id order by p.id;
show trace;
select p.id, count(*), sum(u.id) from mk_post p, mk_comment c, mk_user u where c.post_id = p.id and (u.id = p.owner or u.id = c.writer) group by p.id using index none order by p.id;


evaluate 'Case 4: INNER JOIN, IN of two values from two tables; result = USING INDEX NONE';
select /*+ recompile */ p.id, count(*), sum(u.id) from mk_post p join mk_comment c on c.post_id = p.id join mk_user u on u.id in (p.owner, c.writer) group by p.id order by p.id;
show trace;
select p.id, count(*), sum(u.id) from mk_post p join mk_comment c on c.post_id = p.id join mk_user u on u.id in (p.owner, c.writer) group by p.id using index none order by p.id;


evaluate 'Case 5: LEFT JOIN, an equality with a sum of two values from two tables; result = USING INDEX NONE';
select /*+ recompile */ p.id, count(*), count(u.id), sum(u.id) from mk_post p left join mk_comment c on c.post_id = p.id left join mk_user u on u.id = p.owner + c.writer group by p.id order by p.id;
show trace;
select p.id, count(*), count(u.id), sum(u.id) from mk_post p left join mk_comment c on c.post_id = p.id left join mk_user u on u.id = p.owner + c.writer group by p.id using index none order by p.id;


evaluate 'Case 6: INNER JOIN, BETWEEN with bounds from two tables; result = USING INDEX NONE';
select /*+ recompile */ p.id, count(*), sum(u.id) from mk_post p join mk_comment c on c.post_id = p.id join mk_user u on u.id between p.owner and c.writer group by p.id order by p.id;
show trace;
select p.id, count(*), sum(u.id) from mk_post p join mk_comment c on c.post_id = p.id join mk_user u on u.id between p.owner and c.writer group by p.id using index none order by p.id;


evaluate 'Case 7: INNER JOIN, OR of three equalities with values from three tables; result = USING INDEX NONE';
select /*+ recompile */ p.id, count(*), sum(u.id) from mk_post p join mk_comment c on c.post_id = p.id join mk_tag g on g.comment_id = c.id join mk_user u on u.id = p.owner or u.id = c.writer or u.id = g.tagger group by p.id order by p.id;
show trace;
select p.id, count(*), sum(u.id) from mk_post p join mk_comment c on c.post_id = p.id join mk_tag g on g.comment_id = c.id join mk_user u on u.id = p.owner or u.id = c.writer or u.id = g.tagger group by p.id using index none order by p.id;


evaluate 'Case 8: a condition no index can use stays a scan of mk_user; result = USING INDEX NONE';
select /*+ recompile */ p.id, count(*), sum(u.id) from mk_post p join mk_comment c on c.post_id = p.id join mk_user u on u.id + 0 = p.owner or u.id + 0 = c.writer group by p.id order by p.id;
show trace;
select p.id, count(*), sum(u.id) from mk_post p join mk_comment c on c.post_id = p.id join mk_user u on u.id + 0 = p.owner or u.id + 0 = c.writer group by p.id using index none order by p.id;


evaluate 'Case 9: the two earlier tables share no condition, mk_user stays a scan; result = USING INDEX NONE';
select /*+ recompile */ p.id, c.id, count(*), sum(u.id) from mk_post p, mk_comment c, mk_user u where (u.id = p.owner or u.id = c.writer) and p.id < 4 and c.id < 5 group by p.id, c.id order by p.id, c.id;
show trace;
select p.id, c.id, count(*), sum(u.id) from mk_post p, mk_comment c, mk_user u where (u.id = p.owner or u.id = c.writer) and p.id < 4 and c.id < 5 group by p.id, c.id using index none order by p.id, c.id;


evaluate 'Case 10: the other tables already fill one partition to the size limit, mk_user stays a scan; result = USING INDEX NONE';
-- 27 tables joined by their keys fill one partition to the largest size the optimizer plans; joining mk_user to it
-- would skip the cost-based optimization, so mk_user stays a partition of its own as before the change
select /*+ recompile */ count(*), sum(u.id) from mk_post paa, mk_post pab, mk_post pac, mk_post pad, mk_post pae, mk_post paf, mk_post pag, mk_post pah, mk_post pai, mk_post paj, mk_post pak, mk_post pal, mk_post pam, mk_post pan, mk_post pao, mk_post pap, mk_post paq, mk_post par, mk_post pas, mk_post pat, mk_post pau, mk_post pav, mk_post paw, mk_post pax, mk_post pay, mk_post paz, mk_post pba, mk_user u where paa.id = pab.id and pab.id = pac.id and pac.id = pad.id and pad.id = pae.id and pae.id = paf.id and paf.id = pag.id and pag.id = pah.id and pah.id = pai.id and pai.id = paj.id and paj.id = pak.id and pak.id = pal.id and pal.id = pam.id and pam.id = pan.id and pan.id = pao.id and pao.id = pap.id and pap.id = paq.id and paq.id = par.id and par.id = pas.id and pas.id = pat.id and pat.id = pau.id and pau.id = pav.id and pav.id = paw.id and paw.id = pax.id and pax.id = pay.id and pay.id = paz.id and paz.id = pba.id and (u.id = paa.owner or u.id = pab.owner);
show trace;
-- trace goes off before the last query that no show trace reads: its plan would stay in the
-- session and the next file's first show trace over a cached plan would print it
set trace off;
select count(*), sum(u.id) from mk_post paa, mk_post pab, mk_post pac, mk_post pad, mk_post pae, mk_post paf, mk_post pag, mk_post pah, mk_post pai, mk_post paj, mk_post pak, mk_post pal, mk_post pam, mk_post pan, mk_post pao, mk_post pap, mk_post paq, mk_post par, mk_post pas, mk_post pat, mk_post pau, mk_post pav, mk_post paw, mk_post pax, mk_post pay, mk_post paz, mk_post pba, mk_user u where paa.id = pab.id and pab.id = pac.id and pac.id = pad.id and pad.id = pae.id and pae.id = paf.id and paf.id = pag.id and pag.id = pah.id and pah.id = pai.id and pai.id = paj.id and paj.id = pak.id and pak.id = pal.id and pal.id = pam.id and pam.id = pan.id and pan.id = pao.id and pao.id = pap.id and pap.id = paq.id and paq.id = par.id and par.id = pas.id and pas.id = pat.id and pat.id = pau.id and pau.id = pav.id and pav.id = paw.id and paw.id = pax.id and pax.id = pay.id and pay.id = paz.id and paz.id = pba.id and (u.id = paa.owner or u.id = pab.owner) using index none;

drop table mk_user, mk_post, mk_comment, mk_tag;
