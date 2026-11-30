--test: CBRD-28454 ORDER BY <key> LIMIT n with a literal LIMIT keeps the scan of the key order that stops at the LIMIT
--test: The share of its rows the ordered scan reads is the LIMIT over the estimated rows of the query. Those rows count the
--test: inner of a semi or anti join by its match, not as a factor of a cartesian product, and a term priced by a default
--test: selectivity (a function of a column) does not lower them.
--+ holdcas on;
drop view if exists t28454_ev_v;
drop table if exists t28454_ord, t28454_itm, t28454_ev;

create table t28454_ord (oid int primary key, amount numeric(12,2) not null);
create table t28454_itm (iid int primary key, oid int not null, product_id int not null);
create index i_t28454_itm_oid on t28454_itm (oid);
create index i_t28454_itm_pid on t28454_itm (product_id);
insert into t28454_ord select rownum, cast(mod(rownum * 104729, 499000) / 100.0 as numeric(12,2)) from db_attribute a, db_attribute b, db_class c limit 20000;
insert into t28454_itm select rownum, mod(rownum * 7919, 20000) + 1, least(200, greatest(1, cast(floor(exp((mod(rownum * 104729, 200000) + 0.5) / 200000.0 * 5.878 - 0.5772)) as int))) from db_attribute a, db_attribute b, db_class c limit 200000;

create table t28454_ev (eid int primary key, category int not null, payload varchar(200) not null);
create index i_t28454_ev_cat on t28454_ev (category);
insert into t28454_ev select rownum, mod(rownum * 7919, 100) + 1, 'data_' || lpad(cast(mod(rownum * 104729, 50000) as varchar), 15 + mod(mod(rownum * 104729, 50000), 4), '0') from db_attribute a, db_attribute b, db_class c limit 200000;
create view t28454_ev_v as select eid, category, payload from t28454_ev where replace(replace(replace(payload, 'a', ''), 'b', ''), 'c', '') <> '' and instr(payload, substring(payload, length(payload) - 2, 3)) > 0;

update statistics on t28454_ord, t28454_itm, t28454_ev with fullscan;
commit;

set trace on;

--test: Case 1. NOT EXISTS (an anti join that keeps almost every order) ORDER BY the primary key LIMIT 200
select o.oid, o.amount from t28454_ord o where not exists (select 1 from t28454_itm i where i.oid = o.oid and i.product_id = 9999) order by o.oid limit 200;
show trace;

--test: Case 2. a view whose function terms keep every row, ORDER BY the primary key LIMIT 20
select v.eid, v.category from t28454_ev_v v where v.category = 42 order by v.eid limit 20;
show trace;

--test: Case 3. the same query as Case 1 with host variables
prepare s3 from 'select o.oid, o.amount from t28454_ord o where not exists (select 1 from t28454_itm i where i.oid = o.oid and i.product_id = ?) order by o.oid limit ?';
execute s3 using 9999, 200;
show trace;
deallocate prepare s3;

set trace off;

drop view t28454_ev_v;
drop table t28454_ord, t28454_itm, t28454_ev;
commit;
--+ holdcas off;
