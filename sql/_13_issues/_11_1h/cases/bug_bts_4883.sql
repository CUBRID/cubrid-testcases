create table tb(a int, b nchar(10), c nchar varying(10), d cfile);

insert into tb values(1, N'', N'abc', char_to_cfile(''));
insert into tb values(2, N'abc', N'', char_to_cfile('cfile2'));
insert into tb values(3, N'def', N'ghi', 'cfile3');

select cast(d as nchar(10)) from tb;
select cast(d as nchar varying(10)) from tb;

update tb set b=d;
select a, b from tb order by a;

update tb set c = d;
select a, c from tb order by a;

select cast(char_to_cfile('') as nchar(10));
select cast(char_to_cfile('aabbcc') as nchar(10));
select cast(char_to_cfile('') as nchar varying(10));
select cast(char_to_cfile('aabbcc') as nchar varying(10));

drop table tb;
