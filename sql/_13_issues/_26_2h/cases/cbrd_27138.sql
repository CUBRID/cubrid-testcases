/**
 *  This test case verifies CBRD-27138: a join of 28 or more tables silently lost cost-based optimization
 *
 *  The planner indexes its join_info vector by a subset bitmask of the nodes of a join partition, so it gives up
 *  when a partition holds more than 27 tables on a 64-bit build and the statement runs in the syntactic join order.
 *  Before the fix the plan dump then printed no plan section at all, which could not be told apart from a dump that
 *  was off. After the fix the dump prints a Query plan line that says the plan was not generated because
 *  cost-based optimization was skipped, and the client records the notification -470 in its error log (not visible to a sql TC).
 *  The limit itself did not change.
 *
 *  The tables jt_a to jt_zb hold the rows 1, 2 and 3 each, with x as the primary key, and each query is a chain of
 *  equalities on x, so every join returns the rows 1, 2 and 3. A 27-table chain is left out - the planner allocates
 *  a join_info vector of 2 to the 27th entries (1 GB) for it.
 *
 *  Coverage:
 *    Case 1:  a 3-table chain is optimized and the dump shows its plan
 *    Case 2:  a 28-table chain is not optimized - the dump says the plan was not generated, and the rows are right
 *    Case 3:  the same 28 tables split into two chains of 14 with no join term between them - each partition is
 *             within the limit, so the dump shows a plan
 */

drop table if exists jt_a, jt_b, jt_c, jt_d, jt_e, jt_f, jt_g, jt_h, jt_i, jt_j, jt_k, jt_l, jt_m, jt_n, jt_o, jt_p, jt_q, jt_r, jt_s, jt_t, jt_u, jt_v, jt_w, jt_x, jt_y, jt_z, jt_za, jt_zb;

create table jt_a (x int primary key);
insert into jt_a values (1), (2), (3);
create table jt_b (x int primary key);
insert into jt_b values (1), (2), (3);
create table jt_c (x int primary key);
insert into jt_c values (1), (2), (3);
create table jt_d (x int primary key);
insert into jt_d values (1), (2), (3);
create table jt_e (x int primary key);
insert into jt_e values (1), (2), (3);
create table jt_f (x int primary key);
insert into jt_f values (1), (2), (3);
create table jt_g (x int primary key);
insert into jt_g values (1), (2), (3);
create table jt_h (x int primary key);
insert into jt_h values (1), (2), (3);
create table jt_i (x int primary key);
insert into jt_i values (1), (2), (3);
create table jt_j (x int primary key);
insert into jt_j values (1), (2), (3);
create table jt_k (x int primary key);
insert into jt_k values (1), (2), (3);
create table jt_l (x int primary key);
insert into jt_l values (1), (2), (3);
create table jt_m (x int primary key);
insert into jt_m values (1), (2), (3);
create table jt_n (x int primary key);
insert into jt_n values (1), (2), (3);
create table jt_o (x int primary key);
insert into jt_o values (1), (2), (3);
create table jt_p (x int primary key);
insert into jt_p values (1), (2), (3);
create table jt_q (x int primary key);
insert into jt_q values (1), (2), (3);
create table jt_r (x int primary key);
insert into jt_r values (1), (2), (3);
create table jt_s (x int primary key);
insert into jt_s values (1), (2), (3);
create table jt_t (x int primary key);
insert into jt_t values (1), (2), (3);
create table jt_u (x int primary key);
insert into jt_u values (1), (2), (3);
create table jt_v (x int primary key);
insert into jt_v values (1), (2), (3);
create table jt_w (x int primary key);
insert into jt_w values (1), (2), (3);
create table jt_x (x int primary key);
insert into jt_x values (1), (2), (3);
create table jt_y (x int primary key);
insert into jt_y values (1), (2), (3);
create table jt_z (x int primary key);
insert into jt_z values (1), (2), (3);
create table jt_za (x int primary key);
insert into jt_za values (1), (2), (3);
create table jt_zb (x int primary key);
insert into jt_zb values (1), (2), (3);

evaluate 'Case 1: a 3-table chain is optimized; result = a plan and the rows 1, 2, 3';
--@queryplan
select /*+ recompile */ jt_a.x, jt_c.x from jt_a, jt_b, jt_c where jt_a.x = jt_b.x and jt_b.x = jt_c.x order by jt_a.x;

evaluate 'Case 2: a 28-table chain is not optimized; result = plan not generated and the rows 1, 2, 3';
--@queryplan
select /*+ recompile */ jt_a.x, jt_zb.x from jt_a, jt_b, jt_c, jt_d, jt_e, jt_f, jt_g, jt_h, jt_i, jt_j, jt_k, jt_l, jt_m, jt_n, jt_o, jt_p, jt_q, jt_r, jt_s, jt_t, jt_u, jt_v, jt_w, jt_x, jt_y, jt_z, jt_za, jt_zb where jt_a.x = jt_b.x and jt_b.x = jt_c.x and jt_c.x = jt_d.x and jt_d.x = jt_e.x and jt_e.x = jt_f.x and jt_f.x = jt_g.x and jt_g.x = jt_h.x and jt_h.x = jt_i.x and jt_i.x = jt_j.x and jt_j.x = jt_k.x and jt_k.x = jt_l.x and jt_l.x = jt_m.x and jt_m.x = jt_n.x and jt_n.x = jt_o.x and jt_o.x = jt_p.x and jt_p.x = jt_q.x and jt_q.x = jt_r.x and jt_r.x = jt_s.x and jt_s.x = jt_t.x and jt_t.x = jt_u.x and jt_u.x = jt_v.x and jt_v.x = jt_w.x and jt_w.x = jt_x.x and jt_x.x = jt_y.x and jt_y.x = jt_z.x and jt_z.x = jt_za.x and jt_za.x = jt_zb.x order by jt_a.x;

-- no join term links jt_n (the 14th table) and jt_o (the 15th), so the join graph has two partitions of 14 tables
evaluate 'Case 3: two chains of 14 tables are two partitions within the limit; result = a plan and 9 rows';
--@queryplan
select /*+ recompile */ jt_a.x, jt_zb.x from jt_a, jt_b, jt_c, jt_d, jt_e, jt_f, jt_g, jt_h, jt_i, jt_j, jt_k, jt_l, jt_m, jt_n, jt_o, jt_p, jt_q, jt_r, jt_s, jt_t, jt_u, jt_v, jt_w, jt_x, jt_y, jt_z, jt_za, jt_zb where jt_a.x = jt_b.x and jt_b.x = jt_c.x and jt_c.x = jt_d.x and jt_d.x = jt_e.x and jt_e.x = jt_f.x and jt_f.x = jt_g.x and jt_g.x = jt_h.x and jt_h.x = jt_i.x and jt_i.x = jt_j.x and jt_j.x = jt_k.x and jt_k.x = jt_l.x and jt_l.x = jt_m.x and jt_m.x = jt_n.x and jt_o.x = jt_p.x and jt_p.x = jt_q.x and jt_q.x = jt_r.x and jt_r.x = jt_s.x and jt_s.x = jt_t.x and jt_t.x = jt_u.x and jt_u.x = jt_v.x and jt_v.x = jt_w.x and jt_w.x = jt_x.x and jt_x.x = jt_y.x and jt_y.x = jt_z.x and jt_z.x = jt_za.x and jt_za.x = jt_zb.x order by jt_a.x, jt_zb.x;

drop table jt_a, jt_b, jt_c, jt_d, jt_e, jt_f, jt_g, jt_h, jt_i, jt_j, jt_k, jt_l, jt_m, jt_n, jt_o, jt_p, jt_q, jt_r, jt_s, jt_t, jt_u, jt_v, jt_w, jt_x, jt_y, jt_z, jt_za, jt_zb;
