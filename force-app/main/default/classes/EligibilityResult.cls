/** Outcome of an eligibility check: a 0-100 score, a status and human-readable reasons. */
public with sharing class EligibilityResult {
    public static final String ELIGIBLE = 'Eligible';
    public static final String MANUAL_REVIEW = 'Manual Review';
    public static final String NOT_ELIGIBLE = 'Not Eligible';

    public Integer score = 0;
    public String status;
    public Boolean hardFail = false;
    public Boolean needsReview = false;
    public String primaryRejectionReason;
    public List<String> notes = new List<String>();

    public void addPoints(Integer points, String note) {
        score += points;
        notes.add('+' + points + '  ' + note);
    }

    public void fail(String rejectionReason, String note) {
        hardFail = true;
        if (primaryRejectionReason == null) {
            primaryRejectionReason = rejectionReason;
        }
        notes.add('FAIL  ' + note);
    }

    public void flagForReview(String note) {
        needsReview = true;
        notes.add('REVIEW  ' + note);
    }

    public String notesAsText() {
        return String.join(notes, '\n');
    }
}
