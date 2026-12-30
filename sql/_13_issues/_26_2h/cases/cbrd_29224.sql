/**
 *  This test case verifies CBRD-29224: ON DUPLICATE KEY UPDATE on a partitioned table stores the CLOB of the
 *  updated row in the LOB file of the partition that holds the row
 *
 *  Before the fix, the CLOB went to the LOB file of the partitioned table itself. A SELECT right after the
 *  statement still read it, but DROP TABLE of the partitioned table removed that file. So the case promotes the
 *  partitions, drops the partitioned table and then reads the promoted tables. Before the fix, the SELECT of
 *  Case 1 and Case 2 failed because the LOB value no longer existed.
 *
 *  Coverage:
 *    Case 1: the statement does not assign the CLOB
 *    Case 2: the statement assigns the CLOB
 *    Case 3: the statement changes the partition key, and the row moves to another partition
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

evaluate 'Case 1 and Case 2: the CLOB that is not assigned (id 1) and the CLOB that is assigned (id 2) are in p0';
select id, n, clob_length (c) as len,
       if (md5 (clob_to_char (c)) = md5 (if (id = 1, repeat ('a', 40000), repeat ('d', 50000))), 'ok', 'nok') as content
  from t_odku_lob__p__p0 order by id;

evaluate 'Case 3: the CLOB of the row that moved (id 13) is in p1';
select id, n, clob_length (c) as len,
       if (md5 (clob_to_char (c)) = md5 (repeat ('c', 40000)), 'ok', 'nok') as content
  from t_odku_lob__p__p1 order by id;

drop table t_odku_lob__p__p0, t_odku_lob__p__p1;
