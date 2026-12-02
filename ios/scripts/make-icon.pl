#!/usr/bin/env perl
# Generates Resources/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png
# — a placeholder tennis-court motif on the turf palette. Pure Perl
# (Compress::Zlib is core), so it runs on any stock macOS without image tools.
# Replace the PNG with a designed icon before shipping.
use strict;
use warnings;
use Compress::Zlib ();

my $W = 1024;
my $H = 1024;
my $raw = '';

my $lime = [0xD9, 0xFF, 0x5A];

for my $y (0 .. $H - 1) {
    my $row = "\x00"; # PNG filter: none
    my $t = $y / ($H - 1);
    for my $x (0 .. $W - 1) {
        # Vertical gradient turf-900 -> turf-950
        my $r = int(0x07 + (0x04 - 0x07) * $t);
        my $g = int(0x1D + (0x13 - 0x1D) * $t);
        my $b = int(0x13 + (0x0D - 0x13) * $t);

        # Tennis court: outer boundary + center line + net + service lines
        my $line = 0;
        my $outer = 96;      # court inset
        my $inner = 928;     # court extent
        my $thick = 8;       # line thickness
        my $in = $x >= $outer && $x <= $inner && $y >= $outer && $y <= $inner;

        my $border = $in && (
            $x <= $outer + $thick || $x >= $inner - $thick
         || $y <= $outer + $thick || $y >= $inner - $thick
        );
        my $centerV = $in && $x >= 508 && $x <= 516;                    # full center line
        my $net     = $in && $y >= 508 && $y <= 516;                    # net
        my $servT   = $in && $y >= 300 && $y <= 308;                    # service line (top half)
        my $servB   = $in && $y >= 716 && $y <= 724;                    # service line (bottom half)
        my $servCenter = $in && $x >= 508 && $x <= 516
            && (($y >= 300 && $y <= 508) || ($y >= 516 && $y <= 724));  # service T verticals

        if ($border || $centerV || $net || $servT || $servB || $servCenter) {
            ($r, $g, $b) = @$lime;
        }

        $row .= pack('C3', $r, $g, $b);
    }
    $raw .= $row;
}

my $idat = Compress::Zlib::compress($raw);

sub chunk {
    my ($type, $data) = @_;
    my $len = pack('N', length($data));
    my $crc = Compress::Zlib::crc32($type . $data);
    return $len . $type . $data . pack('N', $crc);
}

my $png = "\x89PNG\r\n\x1a\n"
    . chunk('IHDR', pack('NNCCCCC', $W, $H, 8, 2, 0, 0, 0))  # 8-bit RGB
    . chunk('IDAT', $idat)
    . chunk('IEND', '');

my $out = 'Resources/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png';
open my $fh, '>:raw', $out or die "cannot write $out: $!";
print {$fh} $png;
close $fh;
print "Wrote $out\n";
