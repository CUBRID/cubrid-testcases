--TEST: Core dumped when passing bfile/cfile value to the 'max_value' parameter of width_bucket() function.


drop table if exists foo;

create table foo(a int, b cfile);
insert into foo values(1, '1');

--core dumped
select width_bucket(a, 1, b, 3) from foo order by 1;


drop table foo;

