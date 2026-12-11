--1. insert unmatched types into bfile column

create table insert5_tb (a int auto_increment, b bfile);

--insert char type into bfile column
--error
insert into insert5_tb (b) values ('aaa');

--insert nchar/nchar varying type into bfile column
--error
insert into insert5_tb (b) values (x'aaa');

--insert bit/bit varying type into bfile column
--error
insert into insert5_tb (b) values (b'0011');

--insert numeric/int/smallint/monetary type into bfile column
--error
insert into insert5_tb (b) values (123);

--insert float/double type into bfile column
--error
insert into insert5_tb (b) values (123.456);

--insert date type into bfile column
--error
insert into insert5_tb (b) values ('1/1/2008');

--insert time type into bfile column
--error
insert into insert5_tb (b) values ('1:1:1 pm');

--insert timestamp type into bfile column
--error
insert into insert5_tb (b) values ('01/31/1994 8:15:00 pm');

--insert set type into bfile column
--error
insert into insert5_tb (b) values ({10, 20});

--insert multiset type into bfile column
--error
insert into insert5_tb (b) values ({'abc','def'});

--insert sequence type into bfile column
--error
insert into insert5_tb (b) values ({50,60,70});

--insert cfile type into bfile column
--error
insert into insert5_tb (b) values (to_cfile('character'));

delete from insert5_tb;
drop table insert5_tb;



--2. insert unmatched types into cfile column

create table insert5_tb (a int auto_increment, b cfile);

--insert char type into cfile column
--error
insert into insert5_tb (b) values ('aaa');

--insert nchar/nchar varying type into cfile column
--error
insert into insert5_tb (b) values (x'aaa');

--insert bit/bit varying type into cfile column
--error
insert into insert5_tb (b) values (b'0011');

--insert numeric/int/smallint/monetary type into cfile column
--error
insert into insert5_tb (b) values (123);

--insert float/double type into cfile column
--error
insert into insert5_tb (b) values (123.456);

--insert date type into cfile column
--error
insert into insert5_tb (b) values ('1/1/2008');

--insert time type into cfile column
--error
insert into insert5_tb (b) values ('1:1:1 pm');

--insert timestamp type into cfile column
--error
insert into insert5_tb (b) values ('01/31/1994 8:15:00 pm');

--insert set type into cfile column
--error
insert into insert5_tb (b) values ({10, 20});

--insert multiset type into cfile column
--error
insert into insert5_tb (b) values ({'abc','def'});

--insert sequence type into cfile column
--error
insert into insert5_tb (b) values ({50,60,70});

--insert bfile type into cfile column
--error
insert into insert5_tb (b) values (to_bfile(x'1001'));

delete from insert5_tb;
drop table insert5_tb;



--3. insert null/empty string/space/nothing into bfile/cfile column

create table insert5_tb (a int, b bfile, c cfile);
insert into insert5_tb values(1, null, null);
--error
--insert into insert5_tb values(2, "", "");
--error
--insert into insert5_tb values(3, " ", " ");
--error
insert into insert5_tb values(2, '', '');
--error
insert into insert5_tb values(2, ' ', ' ');
insert into insert5_tb (a) values (4);

select a,bfile_to_bit(b),cfile_to_char(c) from insert5_tb order by 1, 2, 3;

delete from insert5_tb;
drop table insert5_tb;

