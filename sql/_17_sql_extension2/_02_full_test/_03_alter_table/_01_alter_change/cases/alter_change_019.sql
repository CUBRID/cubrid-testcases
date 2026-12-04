--change the type of a bfile column to other types

create class coo(
        col1 bfile,
        col2 bfile,
        col3 bfile,
        col4 bfile,
        col5 bfile,
        col6 bfile,
        col7 bfile,
        col8 bfile,
        col9 bfile,
        col10 bfile,
        col11 bfile,
        col12 bfile,
        col13 bfile,
        col14 bfile,
        col15 bfile,
        col16 bfile,
        col17 bfile,
        col18 bfile,
        col19 bfile,
	col20 bfile
);

insert into coo (col1, col2, col3, col4, col5, col6, col7, col8, col9, col10, col11, col12, col13, col14,col15, col16, col17, col18, col19, col20)
 values(bit_to_bfile(X'abcd'), bit_to_bfile(X'abcd'), bit_to_bfile(X'abcd'), bit_to_bfile(X'abcd'), bit_to_bfile(X'abcd'), bit_to_bfile(X'abcd'), bit_to_bfile(X'abcd'), bit_to_bfile(X'abcd'), bit_to_bfile(X'abcd'), bit_to_bfile(X'abcd'), 
	bit_to_bfile(X'abcd'), bit_to_bfile(X'abcd'), bit_to_bfile(X'abcd'), bit_to_bfile(X'abcd'), bit_to_bfile(X'abcd'), bit_to_bfile(X'abcd'), bit_to_bfile(X'abcd'), bit_to_bfile(X'abcd'), bit_to_bfile(X'abcd'), bit_to_bfile(X'abcd'));

insert into coo (col1, col2, col3, col4, col5, col6, col7, col8, col9, col10, col11, col12, col13, col14,col15, col16, col17, col18, col19, col20)
 values(bit_to_bfile(B'1010101'), bit_to_bfile(B'1010101'), bit_to_bfile(B'1010101'), bit_to_bfile(B'1010101'), bit_to_bfile(B'1010101'), bit_to_bfile(B'1010101'), bit_to_bfile(B'1010101'), bit_to_bfile(B'1010101'), bit_to_bfile(B'1010101'), bit_to_bfile(B'1010101'), 
	bit_to_bfile(B'1010101'), bit_to_bfile(B'1010101'), bit_to_bfile(B'1010101'), bit_to_bfile(B'1010101'), bit_to_bfile(B'1010101'), bit_to_bfile(B'1010101'), bit_to_bfile(B'1010101'), bit_to_bfile(B'1010101'), bit_to_bfile(B'1010101'), bit_to_bfile(B'1010101'));

show columns in coo;

alter table coo change col1 aaa char(20);
select aaa from coo order by 1;
alter table coo change col2 bbb nchar(20);
select bbb from coo order by 1;
alter table coo change col3 ccc nchar varying(20);
select ccc from coo order by 1;
alter table coo change col4 ddd bit(100);
select ddd from coo order by 1;
alter table coo change col5 eee bit varying(100);
select eee from coo order by 1;
alter table coo change col6 fff numeric;
select fff from coo order by 1;
alter table coo change col7 ggg integer;
select ggg from coo order by 1;
alter table coo change col8 hhh smallint;
select hhh from coo order by 1;
alter table coo change col9 iii monetary;
select iii from coo order by 1;
alter table coo change col10 jjj float;
select jjj from coo order by 1;
alter table coo change col11 kkk double;
select kkk from coo order by 1;
alter table coo change col12 lll date;
select lll from coo order by 1;
alter table coo change col13 mmm time;
select mmm from coo order by 1;
alter table coo change col14 nnn timestamp;
select nnn from coo order by 1;
alter table coo change col15 ooo set;
select ooo from coo order by 1;
alter table coo change col16 ppp multiset;
select ppp from coo order by 1;
alter table coo change col17 qqq sequence;
select qqq from coo order by 1;
--change to the same type
alter table coo change col18 rrr bfile;
select bfile_to_bit(rrr) from coo order by 1;
alter table coo change col19 sss cfile;
select sss from coo order by 1;
alter table coo change col20 ttt datetime;
select ttt from coo order by 1;

show columns in coo;

delete from coo;
drop table coo;


