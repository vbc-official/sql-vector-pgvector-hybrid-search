#!/usr/bin/env python3
"""Python runner and input validator for sql-vector-pgvector-hybrid-search."""

import argparse
import json
import sys
from pathlib import Path
from typing import Any, Dict, List

SKILL_SPEC: Dict[str, Any] = json.loads(r"""{
  "id": "060",
  "slug": "sql-vector-pgvector-hybrid-search",
  "title": "Hybrid Semantic and Full-Text Search Using pgvector and HNSW",
  "description": "Builds low-latency semantic and hybrid keyword-plus-vector search in PostgreSQL using pgvector HNSW indexes, tsvector BM25/ts_rank, and Reciprocal Rank Fusion.",
  "category": "Database & SQL Engineering",
  "language": "en",
  "nd30Compliant": false,
  "inputsRequired": [
    {
      "field": "Embedding Model & Dimensions",
      "detail": "Vector dimensions (e.g., 384, 768, 1536) and distance metric (cosine, L2, inner product)."
    },
    {
      "field": "Corpus Size & Growth",
      "detail": "Document/chunk count and expected insert/update rate."
    },
    {
      "field": "Filter Predicates",
      "detail": "Mandatory metadata filters such as tenant_id, category, or published_at."
    },
    {
      "field": "Recall & Latency SLA",
      "detail": "Target recall@k (e.g., >= 0.95) and p95 query latency."
    }
  ],
  "workflowSteps": [
    {
      "stepTitle": "Design Schema for Vectors, Text, and Filters",
      "actions": [
        "Store embeddings in vector(N) (or halfvec(N) in pgvector 0.7+ to halve RAM usage with minimal recall loss).",
        "Maintain a generated tsvector column (GENERATED ALWAYS AS (to_tsvector('english', coalesce(title,'') || ' ' || coalesce(body,''))) STORED) with a GIN index."
      ]
    },
    {
      "stepTitle": "Build and Tune the HNSW Index",
      "actions": [
        "Choose the operator class matching your model: vector_cosine_ops (<=>), vector_ip_ops (<#>), or vector_l2_ops (<->).",
        "Tune m (default 16) and ef_construction (default 64; raise to 128-200 for higher recall) while ensuring maintenance_work_mem fits the index build."
      ]
    },
    {
      "stepTitle": "Implement Hybrid Query with Reciprocal Rank Fusion",
      "actions": [
        "Retrieve top-K candidates (e.g., K = 40-100) from the vector CTE and top-K candidates from the full-text GIN CTE.",
        "Fuse scores using RRF: sum(1.0 / (60 + rank_i)) across both lists and return the final top N."
      ]
    },
    {
      "stepTitle": "Handle Selective Metadata Filtering",
      "actions": [
        "Enable pgvector 0.8+ iterative index scans (SET LOCAL hnsw.iterative_scan = strict_order;) when selective WHERE filters starve top-K results.",
        "Alternatively, create partial HNSW indexes or partition by tenant_id for large multi-tenant corpora."
      ]
    },
    {
      "stepTitle": "Benchmark Recall and Tune Runtime ef_search",
      "actions": [
        "Compare HNSW results against an exact sequential scan (SET enable_indexscan = off) on a golden query set.",
        "Tune hnsw.ef_search per session/query (default 40; raise to 80-120 if recall@10 < 0.95)."
      ]
    }
  ],
  "rules": [
    "RRF Formula: score(d) = 1 / (k + rank_vector(d)) + 1 / (k + rank_fts(d)), typically with k = 60.",
    "RAM Sizing: HNSW index performance drops sharply if the index spills out of shared_buffers/OS page cache; use halfvec or binary quantization for large corpora.",
    "Filtered Scan Rule: Without iterative_scan (pgvector >= 0.8), a selective WHERE filter after an HNSW scan of ef_search=40 can return fewer than K rows."
  ],
  "pitfalls": [
    "Using mismatched distance operators (e.g., indexing with vector_l2_ops while querying with <=> cosine distance), causing PostgreSQL to skip the HNSW index.",
    "Querying without a LIMIT on the vector ORDER BY clause, forcing a sequential scan.",
    "Storing 1536-dim float32 vectors for 5M rows without checking RAM (~30 GB raw vectors + HNSW graph overhead), causing severe disk thrashing."
  ],
  "checklist": [
    "Table DDL with vector/halfvec column, generated tsvector column, HNSW index, and GIN index.",
    "Parameterized hybrid search SQL query using CTEs and RRF.",
    "Recall@K benchmark comparing HNSW vs exact scan on representative queries.",
    "Memory sizing calculation for shared_buffers and maintenance_work_mem."
  ]
}""")


def build_template() -> Dict[str, str]:
    """Create starter JSON keyed by every required field."""
    return {item["field"]: "" for item in SKILL_SPEC["inputsRequired"]}


def validate_payload(payload: Dict[str, Any]) -> Dict[str, Any]:
    """Validate input JSON against required fields."""
    missing: List[str] = []
    present: List[str] = []
    for item in SKILL_SPEC["inputsRequired"]:
        field = item["field"]
        val = payload.get(field)
        if val is None or (isinstance(val, str) and not val.strip()):
            missing.append(field)
        else:
            present.append(field)
    total = len(SKILL_SPEC["inputsRequired"])
    score = round((len(present) / total) * 100, 1) if total else 100.0
    return {
        "skill": SKILL_SPEC["slug"],
        "ready": len(missing) == 0,
        "readinessPercent": score,
        "presentFields": present,
        "missingFields": missing,
    }


def render_runbook(payload: Dict[str, Any]) -> str:
    """Render structured Markdown runbook from supplied inputs."""
    lines = [
        f"# Runbook: [{SKILL_SPEC['id']}] {SKILL_SPEC['title']}",
        f"- Category: {SKILL_SPEC['category']}",
        "",
        "## Provided Inputs",
    ]
    for item in SKILL_SPEC["inputsRequired"]:
        field = item["field"]
        lines.append(f"- **{field}**: {payload.get(field, '<missing>')}")
    lines.append("")
    lines.append("## Workflow Steps")
    for idx, step in enumerate(SKILL_SPEC["workflowSteps"], start=1):
        lines.append(f"{idx}. **{step['stepTitle']}**")
        for act in step["actions"]:
            lines.append(f"   - {act}")
    lines.append("")
    lines.append("## Checklist")
    for chk in SKILL_SPEC["checklist"]:
        lines.append(f"- [ ] {chk}")
    return "\n".join(lines)


def main() -> int:
    parser = argparse.ArgumentParser(description=f"Runner for {SKILL_SPEC['slug']}")
    parser.add_argument("--info", action="store_true")
    parser.add_argument("--checklist", action="store_true")
    parser.add_argument("--template", metavar="FILE")
    parser.add_argument("--validate", metavar="FILE")
    parser.add_argument("--runbook", metavar="FILE")
    args = parser.parse_args()

    if args.template:
        out_path = Path(args.template)
        out_path.write_text(json.dumps(build_template(), indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
        print(f"Wrote starter input template to {out_path}")
        return 0
    if args.validate:
        data = json.loads(Path(args.validate).read_text(encoding="utf-8"))
        report = validate_payload(data)
        print(json.dumps(report, indent=2, ensure_ascii=False))
        return 0 if report["ready"] else 2
    if args.runbook:
        data = json.loads(Path(args.runbook).read_text(encoding="utf-8"))
        print(render_runbook(data))
        return 0
    if args.checklist:
        for idx, chk in enumerate(SKILL_SPEC["checklist"], start=1):
            print(f"{idx}. [ ] {chk}")
        return 0

    print(json.dumps({
        "id": SKILL_SPEC["id"],
        "slug": SKILL_SPEC["slug"],
        "title": SKILL_SPEC["title"],
        "category": SKILL_SPEC["category"],
        "requiredInputCount": len(SKILL_SPEC["inputsRequired"]),
        "workflowStepCount": len(SKILL_SPEC["workflowSteps"]),
    }, indent=2, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    sys.exit(main())
