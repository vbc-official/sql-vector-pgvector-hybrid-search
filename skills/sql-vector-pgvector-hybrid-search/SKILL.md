---
name: sql-vector-pgvector-hybrid-search
description: >-
  Use when: Implementing RAG retrieval, semantic product search, or duplicate detection inside PostgreSQL. Builds low-latency semantic and hybrid keyword-plus-vector search in PostgreSQL using pgvector HNSW indexes, tsvector BM25/ts_rank, and Reciprocal Rank Fusion. Produces: Table DDL with vector/halfvec column, generated tsvector column, HNSW index, and GIN index. | Kích hoạt khi cần: Tìm kiếm Ngữ nghĩa và Toàn văn Kết hợp với pgvector và HNSW - Xây dựng tìm kiếm ngữ nghĩa kết hợp từ khóa độ trễ thấp trong PostgreSQL bằng chỉ mục HNSW của pgvector, tsvector BM25/ts_rank và Reciprocal Rank Fusion..
---

# Hybrid Semantic and Full-Text Search Using pgvector and HNSW (Tìm kiếm Ngữ nghĩa và Toàn văn Kết hợp với pgvector và HNSW)

> **Language Rule / Quy tắc ngôn ngữ:** Respond in the user's language (English or Vietnamese) or bilingually when requested.
> **Category / Danh mục:** Database & SQL Engineering | **Repository:** `vbc-official/sql-vector-pgvector-hybrid-search`
> **VI Summary:** Xây dựng tìm kiếm ngữ nghĩa kết hợp từ khóa độ trễ thấp trong PostgreSQL bằng chỉ mục HNSW của pgvector, tsvector BM25/ts_rank và Reciprocal Rank Fusion.

## 1. When to Use / Khi nào kích hoạt
- Implementing RAG retrieval, semantic product search, or duplicate detection inside PostgreSQL.
- Combining dense embedding similarity with exact keyword/SKU matching and metadata filters.
- Tuning pgvector HNSW memory, recall, and filtered-query performance.

## 2. Core Principles & Standards / Nguyên tắc & Tiêu chuẩn
- Hybrid search (dense vector + sparse full-text tsvector) consistently outperforms pure vector search on exact terms, IDs, and acronyms.
- Use HNSW over IVFFlat for most dynamic workloads because HNSW does not require training centroids and handles incremental inserts cleanly.
- Combine ranked lists using Reciprocal Rank Fusion (RRF) so incompatible similarity scales (cosine distance vs ts_rank) merge cleanly.

## 3. Required Inputs / Dữ liệu đầu vào
| Input Field | Requirement & Format |
| :--- | :--- |
| **Embedding Model & Dimensions** | Vector dimensions (e.g., 384, 768, 1536) and distance metric (cosine, L2, inner product). |
| **Corpus Size & Growth** | Document/chunk count and expected insert/update rate. |
| **Filter Predicates** | Mandatory metadata filters such as tenant_id, category, or published_at. |
| **Recall & Latency SLA** | Target recall@k (e.g., >= 0.95) and p95 query latency. |

## 4. Step-by-Step Workflow / Quy trình thực hiện
### Step 1: Design Schema for Vectors, Text, and Filters
  - Store embeddings in vector(N) (or halfvec(N) in pgvector 0.7+ to halve RAM usage with minimal recall loss).
  - Maintain a generated tsvector column (GENERATED ALWAYS AS (to_tsvector('english', coalesce(title,'') || ' ' || coalesce(body,''))) STORED) with a GIN index.

### Step 2: Build and Tune the HNSW Index
  - Choose the operator class matching your model: vector_cosine_ops (<=>), vector_ip_ops (<#>), or vector_l2_ops (<->).
  - Tune m (default 16) and ef_construction (default 64; raise to 128-200 for higher recall) while ensuring maintenance_work_mem fits the index build.

### Step 3: Implement Hybrid Query with Reciprocal Rank Fusion
  - Retrieve top-K candidates (e.g., K = 40-100) from the vector CTE and top-K candidates from the full-text GIN CTE.
  - Fuse scores using RRF: sum(1.0 / (60 + rank_i)) across both lists and return the final top N.

### Step 4: Handle Selective Metadata Filtering
  - Enable pgvector 0.8+ iterative index scans (SET LOCAL hnsw.iterative_scan = strict_order;) when selective WHERE filters starve top-K results.
  - Alternatively, create partial HNSW indexes or partition by tenant_id for large multi-tenant corpora.

### Step 5: Benchmark Recall and Tune Runtime ef_search
  - Compare HNSW results against an exact sequential scan (SET enable_indexscan = off) on a golden query set.
  - Tune hnsw.ef_search per session/query (default 40; raise to 80-120 if recall@10 < 0.95).

## 5. Rules, Formulas & Guardrails / Quy tắc kiểm soát
- RRF Formula: score(d) = 1 / (k + rank_vector(d)) + 1 / (k + rank_fts(d)), typically with k = 60.
- RAM Sizing: HNSW index performance drops sharply if the index spills out of shared_buffers/OS page cache; use halfvec or binary quantization for large corpora.
- Filtered Scan Rule: Without iterative_scan (pgvector >= 0.8), a selective WHERE filter after an HNSW scan of ef_search=40 can return fewer than K rows.

## 6. Common Pitfalls & Verification Checklist / Lỗi thường gặp & Checklist nghiệm thu
### Common Pitfalls to Avoid
- [!] Using mismatched distance operators (e.g., indexing with vector_l2_ops while querying with <=> cosine distance), causing PostgreSQL to skip the HNSW index.
- [!] Querying without a LIMIT on the vector ORDER BY clause, forcing a sequential scan.
- [!] Storing 1536-dim float32 vectors for 5M rows without checking RAM (~30 GB raw vectors + HNSW graph overhead), causing severe disk thrashing.

### Verification Checklist
- [ ] Table DDL with vector/halfvec column, generated tsvector column, HNSW index, and GIN index.
- [ ] Parameterized hybrid search SQL query using CTEs and RRF.
- [ ] Recall@K benchmark comparing HNSW vs exact scan on representative queries.
- [ ] Memory sizing calculation for shared_buffers and maintenance_work_mem.
