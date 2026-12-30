/**
 *  This test case verifies CBRD-29224: ON DUPLICATE KEY UPDATE on a partitioned table stores the CLOB of the
 *  updated row in the LOB file of the partition that holds the row
 *
 *  Before the fix, the CLOB went to the LOB file of the partitioned table itself, and DROP TABLE of the partitioned
 *  table removed that file. So the case promotes the partitions, drops the partitioned table and then reads the
 *  promoted tables. Before the fix, the SELECT of Case 1 and the SELECT of Case 2 failed because the LOB value no
 *  longer existed.
 *
 *  Each case prints the length, the first characters and the MD5 of the CLOB, so the answer file shows its content.
 *
 *  Coverage:
 *    Case 1: the statement does not assign the CLOB, and p0 keeps the inserted value
 *    Case 2: the statement assigns the CLOB, and p0 keeps the assigned value
 *    Case 3: the statement changes the partition key, and the CLOB moves to p1 with its row, which leaves p0
 *            (control, the same before the fix: a row that moves gets a copy of its CLOB in the partition it goes to)
 */

drop table if exists t_odku_lob, t_odku_lob__p__p0, t_odku_lob__p__p1;

create table t_odku_lob (id int primary key, n int, c clob)
  partition by range (id) (partition p0 values less than (10), partition p1 values less than maxvalue);
insert into t_odku_lob values (1, 0, repeat ('a', 40000)), (2, 0, repeat ('b', 40000)), (3, 0, repeat ('c', 40000));

insert into t_odku_lob values (1, 0, null) on duplicate key update n = n + 1;
insert into t_odku_lob values (2, 0, null) on duplicate key update c = repeat ('d', 50000);
insert into t_odku_lob values (3, 0, null) on duplicate key update id = 13;

alter table t_odku_lob promote partition p0, p1;
drop table t_odku_lob;

evaluate 'Case 1: the CLOB that the statement does not assign (id 1) is in p0';
select id, n, clob_length (c) as len, left (clob_to_char (c), 5) as head, md5 (clob_to_char (c)) as content_md5
  from t_odku_lob__p__p0 where id = 1 order by id;

evaluate 'Case 2: the CLOB that the statement assigns (id 2) is in p0';
select id, n, clob_length (c) as len, left (clob_to_char (c), 5) as head, md5 (clob_to_char (c)) as content_md5
  from t_odku_lob__p__p0 where id = 2 order by id;

evaluate 'Case 3: the row that moved (id 13) is in p1 with its CLOB, and p0 no longer has it';
select id, n, clob_length (c) as len, left (clob_to_char (c), 5) as head, md5 (clob_to_char (c)) as content_md5
  from t_odku_lob__p__p1 order by id;
select id, n from t_odku_lob__p__p0 order by id;

drop table t_odku_lob__p__p0, t_odku_lob__p__p1;
