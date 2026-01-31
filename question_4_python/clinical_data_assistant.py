"""
Question 4 (Bonus): GenAI Clinical Data Assistant (LLM & LangChain)

Goal
----
Translate a free-text question about an AE dataset into a structured JSON intent:
  - target_column: which column to filter (e.g., AESEV, AETERM, AESOC)
  - filter_value: the value to filter for (extracted from the question)

Then execute the filter on the dataframe and return:
  - count of unique subjects (USUBJID)
  - list of matching USUBJID values

If OPENAI_API_KEY is not set, this script uses a Mock LLM but still runs the
complete logic flow: Prompt -> Parse -> Execute.
"""

from __future__ import annotations

import json
import os
import re
from typing import Any, Dict, List, Tuple

import pandas as pd
from dotenv import load_dotenv
from pydantic import BaseModel, Field, ValidationError


class LLMIntent(BaseModel):
    target_column: str = Field(..., description="Column to filter, e.g., AESEV, AETERM, AESOC.")
    filter_value: str = Field(..., description="Value to match/search for in target_column.")


SCHEMA_DESCRIPTION = """
You are working with a clinical adverse events dataset (one row per AE record).

Relevant columns (not exhaustive):
- USUBJID: Unique Subject Identifier (patient ID)
- AETERM: Adverse event preferred term (e.g., "HEADACHE")
- AESOC: Adverse event system organ class (e.g., "CARDIAC DISORDERS")
- AESEV: Adverse event severity/intensity (e.g., "MILD", "MODERATE", "SEVERE")

Task:
Given a user's natural language question, return ONLY a valid JSON object with:
  - "target_column": one of ["AESEV", "AETERM", "AESOC"]
  - "filter_value": extracted value to search for

Rules:
- If question asks about severity/intensity/grade: target_column = AESEV.
- If question asks about a body system / SOC: target_column = AESOC.
- Otherwise (specific condition/term): target_column = AETERM.
"""


def _normalize_str(s: str) -> str:
    return re.sub(r"\s+", " ", s.strip())


def _contains_any(text: str, needles: List[str]) -> bool:
    t = text.lower()
    return any(n.lower() in t for n in needles)


def _extract_value_from_question(question: str) -> str:
    """
    Best-effort extraction for the Mock LLM path.
    For real LLM usage, extraction is handled by the model.
    """
    q = question.strip()

    # If user quoted a term/system/severity, prefer that.
    m_quote = re.search(r"['\"]([^'\"]+)['\"]", q)
    if m_quote:
        return _normalize_str(m_quote.group(1))

    # Examples:
    # - "subjects who had Adverse events of Moderate severity" -> "Moderate"
    m = re.search(r"\b(of|with)\s+([A-Za-z][A-Za-z\s\-\/]+?)(?:\s+(severity|intensity|grade))?\b", q, re.I)
    if m:
        return _normalize_str(m.group(2))

    # Examples:
    # - "Which subjects had Headache?" -> "Headache"
    m_had = re.search(r"\bhad\s+([A-Za-z][A-Za-z\s\-\/]+?)(?:[?.!]|$)", q, re.I)
    if m_had:
        return _normalize_str(m_had.group(1))

    # Fallback: last capitalized-like token group
    m2 = re.search(r"([A-Za-z][A-Za-z\s\-\/]+)$", q)
    if m2:
        return _normalize_str(m2.group(1))

    return _normalize_str(q)


class ClinicalTrialDataAgent:
    def __init__(self, ae_df: pd.DataFrame):
        self.df = ae_df.copy()

        required_cols = {"USUBJID", "AETERM", "AESOC", "AESEV"}
        missing = required_cols.difference(set(self.df.columns))
        if missing:
            raise ValueError(f"Missing required columns in CSV: {sorted(missing)}")

        self.openai_api_key = os.getenv("OPENAI_API_KEY")

    def build_prompt(self, question: str) -> str:
        return _normalize_str(
            f"""
{SCHEMA_DESCRIPTION}

User question:
{question}
"""
        )

    def call_llm(self, prompt: str, question: str) -> Dict[str, Any]:
        # Real LLM path (OpenAI) if configured
        if self.openai_api_key:
            try:
                from langchain_openai import ChatOpenAI
                from langchain_core.messages import HumanMessage, SystemMessage
            except Exception as e:  # pragma: no cover
                raise RuntimeError(
                    "LangChain OpenAI dependencies not available. "
                    "Install requirements.txt or unset OPENAI_API_KEY to use mock mode."
                ) from e

            llm = ChatOpenAI(model="gpt-4o-mini", temperature=0)
            msgs = [
                SystemMessage(content=SCHEMA_DESCRIPTION),
                HumanMessage(
                    content=_normalize_str(
                        f"""
Return ONLY JSON.
Question: {question}
"""
                    )
                ),
            ]
            resp = llm.invoke(msgs)
            text = resp.content if isinstance(resp.content, str) else str(resp.content)
            return json.loads(text)

        # Mock LLM fallback
        q = question.lower()
        if _contains_any(q, ["severity", "intensity", "grade"]):
            target_column = "AESEV"
        elif _contains_any(q, ["soc", "system organ class", "body system", "cardiac", "skin", "gastro", "respiratory"]):
            target_column = "AESOC"
        else:
            target_column = "AETERM"

        filter_value = _extract_value_from_question(question)
        return {"target_column": target_column, "filter_value": filter_value}

    def parse_question(self, question: str) -> LLMIntent:
        prompt = self.build_prompt(question)
        raw = self.call_llm(prompt=prompt, question=question)
        try:
            return LLMIntent.model_validate(raw)
        except ValidationError as e:
            raise ValueError(f"LLM returned invalid JSON schema: {raw}") from e

    def execute_intent(self, intent: LLMIntent) -> Tuple[int, List[str]]:
        col = intent.target_column
        val = intent.filter_value

        if col not in {"AESEV", "AETERM", "AESOC"}:
            raise ValueError(f"Unsupported target_column: {col}")

        # Case-insensitive substring match for flexibility
        series = self.df[col].astype(str)
        mask = series.str.contains(val, case=False, na=False)
        matches = self.df.loc[mask, "USUBJID"].dropna().astype(str).unique().tolist()
        return len(matches), sorted(matches)

    def answer(self, question: str) -> Dict[str, Any]:
        intent = self.parse_question(question)
        n, ids = self.execute_intent(intent)
        return {"question": question, "intent": intent.model_dump(), "unique_subjects": n, "usubjid": ids}


def main() -> None:
    load_dotenv()

    csv_path = os.path.join(os.path.dirname(__file__), "adae.csv")
    if not os.path.exists(csv_path):
        raise FileNotFoundError(
            f"Expected input file not found: {csv_path}\n"
            "Create it first (see make_adae_csv.R in this folder) or place adae.csv here."
        )

    df = pd.read_csv(csv_path)
    agent = ClinicalTrialDataAgent(df)

    example_questions = [
        "Give me the subjects who had Adverse events of Moderate severity.",
        "Which subjects had Headache?",
        "List subjects with Cardiac disorders.",
    ]

    for q in example_questions:
        out = agent.answer(q)
        print(json.dumps(out, indent=2))


if __name__ == "__main__":
    main()

