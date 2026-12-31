--update 2 tables, 1 of which is with reuse_oid option



create table md_bfile1(id1 smallint primary key, col1 char(20), col2 bfile) reuse_oid;
insert into md_bfile1 values(1, 'aaa', bit_to_bfile(B'1010')), (2, 'bbb', bit_to_bfile(B'1101')), (3, 'ccc', bit_to_bfile(B'1011')), (4, 'ddd', bit_to_bfile(B'1110')), (5, 'eee', bit_to_bfile(B'10010')), (6, 'fff', bit_to_bfile(B'10101'));
insert into md_bfile1 values(7, 'ggg', bit_to_bfile(B'101')), (8, 'hhh', bit_to_bfile(B'110')), (9, 'iii', bit_to_bfile(B'111')), (10, 'jjj', bit_to_bfile(B'10111')), (11, 'kkk', bit_to_bfile(B'11001')), (12, 'lll', bit_to_bfile(B'10001'));


create table md_bfile2(id2 smallint, col1 bigint, col2 bfile);
insert into md_bfile2 values(2, 5, bit_to_bfile(B'1')), (4, 10, bit_to_bfile(B'11')), (6, 13, bit_to_bfile(B'1101')), (8, 22, bit_to_bfile(B'10111')), (10, 45, bit_to_bfile(B'10001')), (12, 57, bit_to_bfile(B'10101'));


select id1, col1, bfile_to_bit(col2) from md_bfile1 order by 1;
select id2, col1, bfile_to_bit(col2) from md_bfile2 order by 1;


--TEST: without table aliases, non-equijoin, 1 row updated
update md_bfile1, md_bfile2 set md_bfile1.col1='updated1' where bfile_to_bit(md_bfile1.col2) > (select min(bfile_to_bit(col2)) from md_bfile2) and md_bfile1.col1='lll';
select if (count(*) = 1, 'ok', 'nok') from md_bfile1 where col1='updated1';


--TEST: update and select from the same table, no matched rows
update md_bfile1, md_bfile2 set md_bfile2.col2=bit_to_bfile(bfile_to_bit(md_bfile1.col2)) where bfile_to_bit(md_bfile1.col2) > (select min(bfile_to_bit(col2)) from md_bfile2) and md_bfile1.col1='lll';


--!!!!!!!!!!!!!!!!!!!!!!CUBRID BUG: CUBRIDSUS-8863!!!!!!!!!!!!!!!!!!!!!!!!!!
--TEST: with table aliases, derived table, 3 rows updated
--update (select id1, bfile_to_bit(col2) col2 from md_bfile1) as m1, md_bfile2 m2 set m2.id2=(m1.id1+m2.col1)/3 where m1.col2=bfile_to_bit(m2.col2) and bit_count(m2.id2)=2;
--update (select * from md_bfile1) as m1, md_bfile2 m2 set m2.id2=(m1.id1+m2.col1)/3 where bfile_to_bit(m1.col2)=bfile_to_bit(m2.col2) and bit_count(m2.id2)=2;
update md_bfile1 as m1, md_bfile2 m2 set m2.id2=(m1.id1+m2.col1)/3 where bfile_to_bit(m1.col2)=bfile_to_bit(m2.col2) and bit_count(m2.id2)=2;
--TEST: check update result
select if(count(*)=3, 'ok', 'nok') from md_bfile2 where id2 in (5, 19, 21);


--TEST: inner join, 4 rows updated
update md_bfile1 as m1 inner join md_bfile2 as m2 on bfile_to_bit(m1.col2)=bfile_to_bit(m2.col2) set m2.col2=bit_to_bfile(bfile_to_bit(m1.col2)), m1.id1=(m1.id1*m2.id2) where m1.id1 > (select 9);
select if(count(*)=2, 'ok', 'nok') from md_bfile1 where id1 in (80, 228);


--TEST: left outer join, one table with an alias and the other without
--TEST: update and select from the same table, 1 row updated.
update md_bfile1 m1 left outer join md_bfile2 m2 on bfile_to_bit(m1.col2)=bfile_to_bit(m2.col2) set m2.col2=bit_to_bfile(bfile_to_bit(m1.col2)+B'101'), m1.col1=m2.col1+5 where m1.id1 < (select count(concat(m1.col1, m2.col1)) from md_bfile1 m1 inner join md_bfile2 m2 on m1.id1=m2.id2);
select if (count(*) = 2, 'ok', 'nok') from md_bfile1 where col1 is null;


--TEST: right outer join
--TEST: success, 4 rows updated
update md_bfile1 m1 right outer join md_bfile2 m2 on bfile_to_bit(m1.col2)=bfile_to_bit(m2.col2) set m1.col1='updated2', m2.col2=bit_to_bfile(bfile_to_bit(m1.col2)+B'101') where m1.id1 > (select count(concat(col1, 'a')) from md_bfile2 m2 where id2 < 4);
select if (count(*) = 4, 'ok', 'nok') from md_bfile1 where col1='updated2';


delete m1, m2 from md_bfile1 m1, md_bfile2 m2;

drop table md_bfile1, md_bfile2;






