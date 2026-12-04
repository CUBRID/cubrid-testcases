--TEST: [FilteredIndex] ERROR: System error (generate var) in ../../src/parser/xasl_generation.c (line: 9360) error occurs when creating a filtered index with cfile_from_file() function.

create table t(id integer, textlabel varchar(255), description varchar(4096));

create index idx_t_description on t(description) where char_length(description) < char_length(cfile_from_file('aa'));

create index idx_t_description on t(description) where char_length(description) < char_length(bfile_from_file('aa'));

create index idx_t_description on t(description) where char_length(description) < char_length(char_to_cfile('aa'));

create index idx_t_description on t(description) where char_length(description) < char_length(char_to_bfile('aa'));

create index idx_t_description on t(description) where char_length(description) < char_length(bit_to_bfile(b'010101'));

drop table t;

select cfile_from_file ('aa');

select bfile_from_file ('aa');

create table t (i int, c cfile);

insert into t select 1, cfile_from_file ('aa');

drop table t;

create table t (i int, c bfile);

insert into t select 1, bfile_from_file ('aa');

drop table t;

