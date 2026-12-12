/**
 *  This test case verifies CBRD-26659: complete OOS values through heap, index, view, join, subquery, group, and CTAS reads
 *
 *  A record larger than the inline target of 4060 bytes on a 16 KB page moves its large
 *  variable-length values out of row (OOS), and a value longer than one OOS chunk of 16272 bytes
 *  is split into a chain of chunks. Every read path must return the whole value, joined back from
 *  its chunks. Four rows hold VARBIT payloads of 3000, 4207, 20003, and 33001 bytes, from a value
 *  that stays in the row to one of three chunks. Each case prints the length and the MD5 of each
 *  payload, so that a value that a read path returns cut or from another row shows in the answer
 *  file, and Cases 1 and 5 print the HAS_OOS flag of the record header, which the
 *  SELECT_RECORD_INFO hint returns as the value 8 in t_flags. Cases 1 to 4 print the plan of
 *  the scan that each names. ORDER BY and GROUP BY on the whole value are checked in
 *  cbrd_26659_oos_read_relations.sql, over two values that differ only in the last byte.
 *
 *  Coverage:
 *    Case 1:  rows 2 to 4 hold an OOS value, and a heap scan of only the inline columns returns all four rows
 *    Case 2:  a heap scan returns every payload whole, and each payload equals the value it was inserted with
 *    Case 3:  a scan forced to the primary key returns the same values
 *    Case 4:  a scan forced to the index on (grp, score, id) returns the values of the two rows it selects
 *    Case 5:  CREATE TABLE AS SELECT copies the values, and the copy holds OOS values where the source does
 *    Case 6:  a view returns the same values
 *    Case 7:  a join on grp returns the payloads of both rows of each pair
 *    Case 8:  a correlated EXISTS subquery selects rows 1 and 2 with their values
 *    Case 9:  GROUP BY grp sums the lengths and the amounts of each group
 *    Case 10: the CTAS copy keeps its values after the view and the source table are dropped
 *    Case 11: DROP TABLE removes every table and view of this file from the catalog
 */

drop view if exists v_rp_rows;
drop table if exists t_rp_copy, t_rp_inline, t_rp_rows;

create table t_rp_rows
  (id int, grp int, score int, amount numeric(8,2), label varchar(20),
   payload bit varying, tag bit varying, constraint pk_rp_rows primary key (id));
create index i_rp_grp_score on t_rp_rows (grp, score, id);

-- row 1 has a 3000-byte payload and a 300-byte tag, about 3.4 KB in all, below the inline target of 4060 bytes;
-- rows 2 to 4 have payloads of 4207, 20003, and 33001 bytes, above it, which take one, two, and three OOS chunks of 16272 bytes;
-- each payload is built from three parts with bytes of their own, so a part read out of place changes the MD5
insert into t_rp_rows values
  (1, 2, 40, 10.25, 'inline-one', cast(concat(repeat('aa', 1000), repeat('bb', 1000), repeat('cc', 1000)) as bit varying), cast(repeat('11', 300) as bit varying)),
  (2, 1, 30, 20.50, 'one-chunk', cast(concat(repeat('d1', 1401), repeat('e2', 1403), repeat('f3', 1403)) as bit varying), cast(repeat('22', 300) as bit varying)),
  (3, 2, 20, 30.75, 'two-chunks', cast(concat(repeat('12', 7001), repeat('34', 6501), repeat('56', 6501)) as bit varying), cast(repeat('33', 300) as bit varying)),
  (4, 1, 10, 40.00, 'three-chunks', cast(concat(repeat('78', 11001), repeat('9a', 11000), repeat('bc', 11000)) as bit varying), cast(repeat('44', 300) as bit varying));

-- using index none keeps Cases 1 and 2 on a heap scan, and (+) forces the index that Cases 3 and 4 name
evaluate 'Case 1: rows 2 to 4 hold an OOS value, and a heap scan of only the inline columns returns all four rows';
select /*+ SELECT_RECORD_INFO */ id, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_rp_rows order by id;
--@queryplan
select id, grp, score, amount, label from t_rp_rows where id > 0 using index none order by id;

evaluate 'Case 2: a heap scan returns every payload whole, and each payload equals the value it was inserted with';
--@queryplan
select id, octet_length(payload) as payload_octets, md5(payload) as payload_md5, md5(tag) as tag_md5
  from t_rp_rows where id > 0 using index none order by id;
select id from t_rp_rows
 where id > 0 and payload = case id when 1 then cast(concat(repeat('aa', 1000), repeat('bb', 1000), repeat('cc', 1000)) as bit varying) when 2 then cast(concat(repeat('d1', 1401), repeat('e2', 1403), repeat('f3', 1403)) as bit varying) when 3 then cast(concat(repeat('12', 7001), repeat('34', 6501), repeat('56', 6501)) as bit varying) when 4 then cast(concat(repeat('78', 11001), repeat('9a', 11000), repeat('bc', 11000)) as bit varying) end
 using index none order by id;

evaluate 'Case 3: a scan forced to the primary key returns the same values';
--@queryplan
select id, octet_length(payload) as payload_octets, md5(payload) as payload_md5, md5(tag) as tag_md5
  from t_rp_rows where id > 0 using index pk_rp_rows(+) order by id;

evaluate 'Case 4: a scan forced to the index on (grp, score, id) returns the values of the two rows it selects';
--@queryplan
select id, grp, score, octet_length(payload) as payload_octets, md5(payload) as payload_md5, md5(tag) as tag_md5
  from t_rp_rows where grp = 1 and score between 10 and 30
 using index i_rp_grp_score(+) order by score, id;

evaluate 'Case 5: CREATE TABLE AS SELECT copies the values, and the copy holds OOS values where the source does';
-- t_rp_inline copies only row 1, which has no OOS value
create table t_rp_copy as select * from t_rp_rows using index none;
create table t_rp_inline as select * from t_rp_rows where id = 1 using index none;
select id, octet_length(payload) as payload_octets, md5(payload) as payload_md5, md5(tag) as tag_md5 from t_rp_copy order by id;
select /*+ SELECT_RECORD_INFO */ id, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_rp_copy order by id;
select /*+ SELECT_RECORD_INFO */ id, octet_length(payload) as payload_octets, md5(payload) as payload_md5, md5(tag) as tag_md5, case when mod(t_flags, 16) >= 8 then 1 else 0 end as has_oos from t_rp_inline order by id;

evaluate 'Case 6: a view returns the same values';
create view v_rp_rows as select id, grp, score, amount, label, payload, tag from t_rp_rows;
select id, octet_length(payload) as payload_octets, md5(payload) as payload_md5, md5(tag) as tag_md5 from v_rp_rows order by id;

evaluate 'Case 7: a join on grp returns the payloads of both rows of each pair';
select a.id as left_id, b.id as right_id, md5(a.payload) as left_md5, md5(b.payload) as right_md5
  from t_rp_rows a join t_rp_copy b on a.grp = b.grp and a.id < b.id
 order by a.id, b.id;

evaluate 'Case 8: a correlated EXISTS subquery selects rows 1 and 2 with their values';
select a.id, octet_length(a.payload) as payload_octets, md5(a.payload) as payload_md5, md5(a.tag) as tag_md5
  from t_rp_rows a where exists
       (select 1 from t_rp_copy b where b.grp = a.grp and b.id > a.id and b.amount > a.amount)
 order by a.id;

evaluate 'Case 9: GROUP BY grp sums the lengths and the amounts of each group';
select grp, count(*) as row_count, sum(octet_length(payload)) as payload_octets,
       sum(amount) as amount_total, count(distinct md5(payload)) as distinct_payloads,
       min(id) as first_id, max(id) as last_id
  from t_rp_rows group by grp order by grp;

evaluate 'Case 10: the CTAS copy keeps its values after the view and the source table are dropped';
drop view v_rp_rows;
drop table t_rp_rows;
select id, octet_length(payload) as payload_octets, md5(payload) as payload_md5, md5(tag) as tag_md5 from t_rp_copy order by id;

evaluate 'Case 11: DROP TABLE removes every table and view of this file from the catalog';
drop table t_rp_copy, t_rp_inline;
select count(*) as fixture_tables from db_class where class_name in ('t_rp_rows', 't_rp_inline', 't_rp_copy', 'v_rp_rows');
