# Hybrid Semantic and Full-Text Search Using pgvector and HNSW (Tìm kiếm Ngữ nghĩa và Toàn văn Kết hợp với pgvector và HNSW)

> **Category / Danh mục:** Database & SQL Engineering | **Repository:** `vbc-official/sql-vector-pgvector-hybrid-search` | **License:** MIT

- **EN:** Builds low-latency semantic and hybrid keyword-plus-vector search in PostgreSQL using pgvector HNSW indexes, tsvector BM25/ts_rank, and Reciprocal Rank Fusion.
- **VI:** **Tìm kiếm Ngữ nghĩa và Toàn văn Kết hợp với pgvector và HNSW** - Xây dựng tìm kiếm ngữ nghĩa kết hợp từ khóa độ trễ thấp trong PostgreSQL bằng chỉ mục HNSW của pgvector, tsvector BM25/ts_rank và Reciprocal Rank Fusion.

---

## 1. Overview & Core Capabilities / Tổng quan & Chức năng

This bilingual SEO skill equips AI agents and practitioners with a complete, repeatable execution workflow for **Hybrid Semantic and Full-Text Search Using pgvector and HNSW** (**Tìm kiếm Ngữ nghĩa và Toàn văn Kết hợp với pgvector và HNSW**):
1. **Input Schema Enforcement / Kiểm tra đầu vào:** Validates 4 required input fields before execution begins.
2. **Structured 5-Step Workflow / Quy trình 5 bước chuẩn:** Guides execution from discovery and standards checks through final deliverable generation.
3. **Guardrails & Quality Gate / Kiểm soát chất lượng:** Enforces domain rules, highlights common failure modes, and provides a 4-item verification checklist.

## 2. When to Use & Sample Prompts / Khi nào sử dụng & Câu lệnh mẫu

- Implementing RAG retrieval, semantic product search, or duplicate detection inside PostgreSQL.
- Combining dense embedding similarity with exact keyword/SKU matching and metadata filters.
- Tuning pgvector HNSW memory, recall, and filtered-query performance.

**Sample Prompts (EN / VI):**
- *"Use `sql-vector-pgvector-hybrid-search` to execute Hybrid Semantic and Full-Text Search Using pgvector and HNSW for my current project."*
- *"Áp dụng skill `sql-vector-pgvector-hybrid-search` (Tìm kiếm Ngữ nghĩa và Toàn văn Kết hợp với pgvector và HNSW) cho dự án hiện tại và xuất checklist nghiệm thu."*
- *"Generate the required input template and verification checklist for Hybrid Semantic and Full-Text Search Using pgvector and HNSW."*

## 3. Core Principles & Standards / Nguyên tắc & Tiêu chuẩn

- Hybrid search (dense vector + sparse full-text tsvector) consistently outperforms pure vector search on exact terms, IDs, and acronyms.
- Use HNSW over IVFFlat for most dynamic workloads because HNSW does not require training centroids and handles incremental inserts cleanly.
- Combine ranked lists using Reciprocal Rank Fusion (RRF) so incompatible similarity scales (cosine distance vs ts_rank) merge cleanly.

## 4. Required Inputs / Dữ liệu đầu vào

| Input Field | Requirement & Format |
| :--- | :--- |
| **Embedding Model & Dimensions** | Vector dimensions (e.g., 384, 768, 1536) and distance metric (cosine, L2, inner product). |
| **Corpus Size & Growth** | Document/chunk count and expected insert/update rate. |
| **Filter Predicates** | Mandatory metadata filters such as tenant_id, category, or published_at. |
| **Recall & Latency SLA** | Target recall@k (e.g., >= 0.95) and p95 query latency. |

**Sample JSON Payload (`input.json`):**
```json
{
  "Embedding Model & Dimensions": "<Vector dimensions (e.g., 384, 768, 1536) and dis>",
  "Corpus Size & Growth": "<Document/chunk count and expected insert/update >",
  "Filter Predicates": "<Mandatory metadata filters such as tenant_id, ca>",
  "Recall & Latency SLA": "<Target recall@k (e.g., >= 0.95) and p95 query la>"
}
```

## 5. Step-by-Step Workflow / Quy trình thực hiện từng bước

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

## 6. Rules, Formulas & Guardrails / Quy tắc & Định mức kiểm soát

- RRF Formula: score(d) = 1 / (k + rank_vector(d)) + 1 / (k + rank_fts(d)), typically with k = 60.
- RAM Sizing: HNSW index performance drops sharply if the index spills out of shared_buffers/OS page cache; use halfvec or binary quantization for large corpora.
- Filtered Scan Rule: Without iterative_scan (pgvector >= 0.8), a selective WHERE filter after an HNSW scan of ef_search=40 can return fewer than K rows.

## 7. Common Pitfalls & Verification Checklist / Lỗi thường gặp & Checklist nghiệm thu

### Common Pitfalls to Avoid
- [!] Using mismatched distance operators (e.g., indexing with vector_l2_ops while querying with <=> cosine distance), causing PostgreSQL to skip the HNSW index.
- [!] Querying without a LIMIT on the vector ORDER BY clause, forcing a sequential scan.
- [!] Storing 1536-dim float32 vectors for 5M rows without checking RAM (~30 GB raw vectors + HNSW graph overhead), causing severe disk thrashing.

### Verification Checklist
- [ ] Table DDL with vector/halfvec column, generated tsvector column, HNSW index, and GIN index.
- [ ] Parameterized hybrid search SQL query using CTEs and RRF.
- [ ] Recall@K benchmark comparing HNSW vs exact scan on representative queries.
- [ ] Memory sizing calculation for shared_buffers and maintenance_work_mem.

## 8. Installation & Repository Layout / Hướng dẫn Cài đặt & Cấu trúc Kho

### Quick Install / Cài đặt nhanh
```bash
git clone https://github.com/vbc-official/sql-vector-pgvector-hybrid-search.git
```

- **Antigravity Plugin:** Copy this repository into `%USERPROFILE%\.gemini\config\plugins\sql-vector-pgvector-hybrid-search` (Windows) or `~/.gemini/config/plugins/sql-vector-pgvector-hybrid-search` (macOS/Linux).
- **Standalone Skill (Antigravity / Claude Code / Codex / Cursor / Gemini CLI):** Copy `skills/sql-vector-pgvector-hybrid-search/` into `.agents/skills/sql-vector-pgvector-hybrid-search` or `.claude/skills/sql-vector-pgvector-hybrid-search`.

### Repository Layout / Cấu trúc tệp
```text
sql-vector-pgvector-hybrid-search/
├── SKILL.md                              # Bilingual EN/VI agent instruction specification
├── skills/sql-vector-pgvector-hybrid-search/SKILL.md         # Plugin-compatible skill path
├── plugin.json                           # Antigravity plugin manifest
├── README.md                             # Bilingual EN/VI user & SEO guide
└── assets/icon.svg
```

## License / Giấy phép

MIT License - Copyright (c) 2026 Vietnam Enterprise Community Development Co., Ltd. (VBC).
