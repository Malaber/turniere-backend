import java.awt.*;
import java.awt.geom.*;
import java.awt.image.BufferedImage;
import java.io.File;
import javax.imageio.ImageIO;

// Run from android/. The launcher and Play icon share the corrected, original medal art.
public final class PlayGraphics {
    static final Color NAVY = new Color(0x061831);
    static final Color BLUE = new Color(0x1149AA);
    static final Color GOLD = new Color(0xFFCE55);

    static Graphics2D canvas(BufferedImage image) {
        var g = image.createGraphics();
        g.setRenderingHint(RenderingHints.KEY_ANTIALIASING, RenderingHints.VALUE_ANTIALIAS_ON);
        g.setRenderingHint(RenderingHints.KEY_INTERPOLATION, RenderingHints.VALUE_INTERPOLATION_BICUBIC);
        g.setRenderingHint(RenderingHints.KEY_TEXT_ANTIALIASING, RenderingHints.VALUE_TEXT_ANTIALIAS_ON);
        return g;
    }

    public static void main(String[] args) throws Exception {
        var destination = new File("captures");
        destination.mkdirs();
        var medal = ImageIO.read(new File("app/src/main/res/drawable-nodpi/medal.png"));
        var icon = new BufferedImage(512, 512, BufferedImage.TYPE_INT_ARGB);
        var g = canvas(icon);
        g.drawImage(medal, 0, 0, 512, 512, null);
        g.dispose();
        File file = new File(destination, "icon.png");
        ImageIO.write(icon, "png", file);
        if (file.length() > 1024 * 1024) throw new IllegalStateException("Oversize Play icon");

        var feature = new BufferedImage(1024, 500, BufferedImage.TYPE_INT_RGB);
        g = canvas(feature);
        g.setPaint(new GradientPaint(0, 0, BLUE, 900, 420, NAVY));
        g.fillRect(0, 0, 1024, 500);
        g.setStroke(new BasicStroke(3f));
        g.setColor(new Color(255,255,255,32));
        for (int r = 190; r <= 440; r += 43) {
            g.draw(new Ellipse2D.Float(269-r,250-r,r*2,r*2));
        }
        g.setColor(new Color(100,166,255,95));
        for (int side : new int[]{-1, 1}) {
            int y = 250 + side * 115;
            g.drawLine(1024, y, 916, y);
            g.drawLine(916, y, 916, 250 + side*165);
            g.drawLine(916, 250 + side*165, 830, 250 + side*165);
        }
        g.setColor(GOLD);
        g.fillOval(823,78,14,14);
        g.fillOval(823,408,14,14);
        var clip = g.getClip();
        g.setClip(new RoundRectangle2D.Float(119,100,300,300,116,116));
        g.drawImage(medal, 98, 79, 342, 342, null);
        g.setClip(clip);
        g.setColor(Color.WHITE);
        g.setFont(new Font(Font.SANS_SERIF, Font.BOLD, 94));
        String title = "turnie.re";
        while (g.getFontMetrics().stringWidth(title) > 478) {
            g.setFont(g.getFont().deriveFont(g.getFont().getSize2D() - 1f));
        }
        g.drawString(title, 468, 279);
        g.setColor(GOLD);
        g.fillRoundRect(472,310,78,7,7,7);
        g.dispose();
        ImageIO.write(feature, "png", new File(destination, "feature.png"));
    }
}
