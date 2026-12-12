"""Download GitSkills v1.0 (the two tables used in RQ1) from Hugging Face into rq1/data/gitskills/.

  artifacts          one row per SKILL.md file (3,797,117 files; dedup_primary=1 marks the
                     1,877,981 distinct skill files)
  artifact_siblings  the other files next to each SKILL.md (used for bundled scripts)

About 13 GB. Requires `pip install huggingface_hub`.
"""
import os
from huggingface_hub import snapshot_download

HERE = os.path.dirname(os.path.abspath(__file__))
snapshot_download(
    repo_id="mvaccargiu/gitskills", repo_type="dataset",
    revision="ebab17454a7c236f8f26b183567f1a126f42e3f8",   # the revision used in the paper
    allow_patterns=["data/artifacts/*.parquet", "data/artifact_siblings/*.parquet"],
    local_dir=os.path.join(HERE, "data", "gitskills"),
)
print("done")
