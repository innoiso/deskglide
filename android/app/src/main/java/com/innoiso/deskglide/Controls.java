package com.innoiso.deskglide;

import android.content.Context;
import android.content.res.ColorStateList;
import android.graphics.Typeface;
import android.graphics.drawable.*;
import android.text.SpannableString;
import android.text.Spanned;
import android.text.style.ImageSpan;
import android.view.*;
import android.widget.*;

final class Controls {
    static final int BG = 0xFF0B1016, PANEL = 0xFF1A2632, ALERT = 0xFFFF9387;
    private final Context c;

    Controls(Context c) {
        this.c = c;
    }

    int dp(double n) {
        return (int) Math.round(n * c.getResources().getDisplayMetrics().density);
    }

    TextView text(String s, int size, int fg, boolean bold) {
        TextView t = new TextView(c);
        t.setText(s);
        t.setTextColor(fg);
        t.setTextSize(size);
        t.setGravity(Gravity.CENTER_VERTICAL);
        t.setTypeface(Typeface.create(bold ? "sans-serif-medium" : "sans-serif", Typeface.NORMAL));
        t.setIncludeFontPadding(false);
        return t;
    }

    LinearLayout row() {
        LinearLayout l = new LinearLayout(c);
        l.setGravity(Gravity.CENTER_VERTICAL);
        l.setOrientation(LinearLayout.HORIZONTAL);
        l.setBaselineAligned(false);
        return l;
    }

    LinearLayout column() {
        LinearLayout l = new LinearLayout(c);
        l.setOrientation(LinearLayout.VERTICAL);
        return l;
    }

    void fill(LinearLayout parent, View child, int height, int top) {
        LinearLayout.LayoutParams p =
                new LinearLayout.LayoutParams(-1, height < 0 ? height : dp(height));
        p.topMargin = dp(top);
        parent.addView(child, p);
    }

    void item(LinearLayout row, View child, float weight) {
        LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(0, -1, weight);
        if (row.getChildCount() > 0) p.leftMargin = dp(8);
        row.addView(child, p);
    }

    void trim(LinearLayout row) {
        boolean first = true;
        for (int i = 0; i < row.getChildCount(); i++) {
            View child = row.getChildAt(i);
            if (child.getVisibility() == View.GONE) continue;
            LinearLayout.LayoutParams p = (LinearLayout.LayoutParams) child.getLayoutParams();
            p.leftMargin = first ? 0 : dp(8);
            first = false;
        }
    }

    Button button(String title, Runnable click) {
        Button b = new Button(c);
        b.setText(title);
        b.setContentDescription(title);
        b.setAllCaps(false);
        b.setTextSize(15);
        b.setTypeface(Typeface.create("sans-serif-medium", Typeface.NORMAL));
        b.setMinHeight(0);
        b.setMinWidth(0);
        b.setPadding(dp(4), 0, dp(4), 0);
        b.setMaxLines(2);
        b.setAutoSizeTextTypeUniformWithConfiguration(
                12, 16, 1, android.util.TypedValue.COMPLEX_UNIT_SP);
        b.setStateListAnimator(null);
        b.setOnClickListener(v -> click.run());
        tint(b, PANEL, PadView.WHITE);
        return b;
    }

    GradientDrawable surface(int color, int radius) {
        GradientDrawable shape = new GradientDrawable();
        shape.setColor(color);
        shape.setCornerRadius(dp(radius));
        return shape;
    }

    void icon(Button b, int res) {
        Drawable icon = c.getDrawable(res).mutate();
        icon.setBounds(0, 0, dp(19), dp(19));
        icon.setTint(b.getCurrentTextColor());
        b.setTag(icon);
        title(b, b.getText().toString());
    }

    void tint(Button b, int bg, int fg) {
        GradientDrawable shape = new GradientDrawable();
        shape.setColor(bg);
        shape.setCornerRadius(dp(16));
        b.setBackground(new RippleDrawable(ColorStateList.valueOf(0x44658099), shape, null));
        b.setTextColor(fg);
        if (b.getTag() instanceof Drawable icon) icon.setTint(fg);
    }

    void title(Button b, String s) {
        b.setContentDescription(s);
        if (b.getTag() instanceof Drawable icon) {
            // The glyph and its title center as a single group, at any button width.
            SpannableString text = new SpannableString("\uFFFC\u00A0\u00A0" + s);
            text.setSpan(
                    new ImageSpan(icon, ImageSpan.ALIGN_CENTER),
                    0,
                    1,
                    Spanned.SPAN_EXCLUSIVE_EXCLUSIVE);
            b.setText(text);
        } else b.setText(s);
    }
}
