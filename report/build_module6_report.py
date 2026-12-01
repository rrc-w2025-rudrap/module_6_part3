from pathlib import Path
import sys
from docx import Document
from docx.shared import Inches, Pt, RGBColor
from docx.oxml.ns import qn
from PIL import Image

root = Path.cwd()
evidence = Path(sys.argv[1]) if len(sys.argv) > 1 else root / "work" / "part3-minikube-evidence"
document = Document()
section = document.sections[0]
section.top_margin = Inches(0.72)
section.bottom_margin = Inches(0.7)
section.left_margin = Inches(0.85)
section.right_margin = Inches(0.85)
normal = document.styles["Normal"]
normal.font.name = "Aptos"
normal.font.size = Pt(11)
for name in ("Title", "Heading 1", "Heading 2"):
    document.styles[name].font.color.rgb = RGBColor(0, 0, 0)
for border in document.styles["Title"].element.iter(qn("w:pBdr")):
    border.getparent().remove(border)
document.add_paragraph("Module 6 Part 3 GitOps Deployment", "Title")
document.add_paragraph("Rudra Patel  |  COMP-4001  |  Yarrow-Mullein Bank Services")
document.add_heading("Pipeline and Deployment", level=1)
document.add_paragraph((evidence / "deployment-summary.txt").read_text(encoding="utf-8").strip())
document.add_paragraph("App repository  https://github.com/rrc-w2025-rudrap/module_6_part3")
document.add_paragraph("GitOps repository  https://github.com/rrc-w2025-rudrap/module_6_part3gitops")
document.add_paragraph("Successful GitHub Actions run  https://github.com/rrc-w2025-rudrap/module_6_part3/actions/runs/46446131580")
document.add_heading("Reflection", level=1)
reflection = (evidence / "reflection.txt").read_text(encoding="utf-8").strip()
if not 200 <= len(reflection.split()) <= 350:
    raise ValueError("Reflection needs 200 to 350 words")
for paragraph in reflection.split("\n\n"):
    document.add_paragraph(paragraph)

captions = {
    "011": "Kubernetes returned the Argo CD services from the argocd namespace.",
    "012": "The Argo CD Applications page after signing in to the runner’s instance.",
    "013": "The Argo CD Application manifest targets the GitOps verification branch and enables self-healing.",
    "014": "The first GitOps revision finished syncing in the Argo CD application.",
    "015": "The Argo CD application during the synchronization-panel check.",
    "016": "The updated GitOps revision reached Synced and Healthy in Argo CD.",
}
images = [number for number in captions if (evidence / f"{number}.png").is_file()]
for number in images:
    heading = document.add_heading(f"Screenshot {number}", level=1)
    heading.paragraph_format.page_break_before = True
    document.add_paragraph(captions[number])
    path = evidence / f"{number}.png"
    with Image.open(path) as screenshot:
        width = min(6.6, 8.0 * screenshot.width / screenshot.height)
    document.add_picture(str(path), width=Inches(width))
missing = sorted(set(captions) - set(images))
if missing:
    document.add_heading("Evidence Still Needed", level=1)
    document.add_paragraph("Screenshots " + ", ".join(missing) + ".")
document.save(root / "work" / "Rudra_Patel_Module_6_Part_3.docx")
